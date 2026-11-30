"""Rebuild the native CH01 character scenes from installed game data (no FBX dependency).

NPCGEOM v2001 PC vertex buffers have a 36-byte stride: position, normal, a rigid
joint index and UV. HMCT supplies triangulated strips/material names. Each index
is checked against the ordered source vertex and animation skeleton before export.
"""
from __future__ import annotations
import io, json, math, re, shlex, shutil, struct, subprocess, sys
from collections import defaultdict
from functools import lru_cache
from pathlib import Path
from PIL import Image
from extract_ch01_skeleton_tracks import (
    clean_name, decode_rotations, decode_dynamic_translations, skip_scale,
    AnimationDecoder, decompress_animation, split_data_into_sections_and_parse,
)

ROOT = Path(__file__).resolve().parents[2]
LEVEL = ROOT/'Levels/CH01_HOBBITON'
COMMON = ROOT/'Common'
TOOLS = ROOT/'work/HMCT/tools'
WORK = ROOT/'work/ch01_actors'
DEST = ROOT/'GodotPrototype/ch01_actors'
SCALE = .017
FAMILIES = {'HobbitPatrolling':'HOBBIT','Hobbit':'HOBBIT','HobbitKid':'HOBBITKID',
            'Gandalf':'GANDALF','Dwarf':'DWARF','Pony':'PONY','Crow':'CROW',
            'Chicken':'CHICKEN','SleepingChicken':'SLEEPINGCHICKEN','Scarecrow':'SCARECROW',
            'Fish_Bass':'BASS','Fish_BottomFeeder':'BOTTOMFEEDER','Fish_Minnows':'MINNOW'}

def creature_scales():
    rows=[shlex.split(line) for line in (COMMON/'AI/CREATURELIST.INFO').read_text('latin1').splitlines() if line.startswith('"')]
    return {row[0]:float(row[13]) for row in rows if len(row)>=19}

def read_layers():
    scales=creature_scales()
    actors = []
    for file in sorted(LEVEL.glob('*.EXPORT')):
        if not file.stat().st_size:
            continue
        local = WORK/file.name
        shutil.copyfile(file,local)
        subprocess.run([TOOLS/'exporttool.exe','-json','-d',local], cwd=WORK, check=True)
        sections = json.loads(Path(str(local)+'.json').read_bytes().decode('utf8','replace'))
        for i, section in enumerate(sections):
            if section['name'] != 'NPC': continue
            row = section['rows'][0]
            def pick(field): return row[field]
            geom = Path(pick('GeometryResource:s')).stem.lower()
            control = sections[i+1]['rows'][0] if sections[i+1]['name']=='PhysControl' else {}
            scope = 'exterior'
            if file.stem == 'FAKE_HOBBITS': scope='legacy_multiplayer_proxy'
            if file.stem == 'BAGEND_INSTANCES1': scope='interior'
            if row['Name:s'].startswith('Cin_Chicken'): scope='cinematic'
            actors.append(dict(guid=pick('GUID:s'),name=pick('Name:s'),model=geom,
                               creature=pick('CreatureType:s'),scale=scales.get(pick('CreatureType:s'),1.0),layer=file.stem,scope=scope,
                               position=pick('Position:fff'),rotation=pick('Rotation:fff'),
                               render=bool(pick('DoRender:d')),collision=bool(pick('DoCollision:d')),
                               idle=control.get('IdleAnim:s','Idle'),weapon=pick('WeaponProp:s')))
    return actors

@lru_cache(None)
def sections(path):
    return split_data_into_sections_and_parse(path.read_bytes())

@lru_cache(maxsize=24)
def read_clip(path, wanted):
    s=sections(path)
    rest=[list(struct.unpack_from('<3f',bytes(j),40)) for j in s['raw']['joints']]
    for a in s['parsed']['anims']:
        if clean_name(a[0]).casefold()!=wanted.casefold(): continue
        frames=a[2][0]; _,count,_,blocks,start,_=a[-1]
        rotations=[[] for _ in range(count)]; translations=[[] for _ in range(count)]
        for index in range(start,start+blocks):
            offset,size,_=s['parsed']['blocks'][index]
            raw=s['raw']['compressed_anim'][offset:]
            m=decompress_animation(raw,size)
            out=AnimationDecoder().decode_animation(raw,size,s,strict=True)['output_buffer']
            n=m['num_frames']
            # Frame 32 is shared by adjacent blocks. Keep the boundary only once.
            keep=n-1 if index<start+blocks-1 else n
            for b in range(count):
                pos=struct.unpack_from('<I',out,4*b)[0]&0x03ffffff
                pos=skip_scale(out,pos,m['scale_indices'][b],n)
                rq,pos=decode_rotations(out,pos,m['rotation_indices'][b],n)
                mode=m['translation_indices'][b]
                if mode in (1,2):
                    tq=[[v/100 for v in struct.unpack_from('<3f',out,pos)]]*n
                else:
                    tq,_=decode_dynamic_translations(out,pos,mode,n,[v/100 for v in rest[b]])
                rotations[b].extend(rq[:keep]); translations[b].extend(tq[:keep])
        if len(rotations[0])!=frames:raise ValueError((path,wanted,len(rotations[0]),frames))
        return clean_name(a[0]), frames,rotations,translations
    raise ValueError((path,wanted))

class Scene:
    def __init__(self):
        self.buf=bytearray()
        self.doc={key:[] for key in ('accessors','bufferViews','materials','animations','images','textures','nodes','meshes','skins')}
        self.doc.update(asset={'version':'2.0','generator':'CH01 native actor exporter'},scene=0)
    def view(self,data):
        self.buf.extend(bytes((-len(self.buf))%4))
        v={'buffer':0,'byteOffset':len(self.buf),'byteLength':len(data)}
        self.doc['bufferViews'].append(v);self.buf.extend(data)
        return len(self.doc['bufferViews'])-1
    def acc(self,values,typ,kind,bounds=False):
        fmt,ct={'f':('f',5126),'u':('H',5123)}[kind]
        n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[typ]
        pack=struct.Struct('<'+str(n)+fmt).pack
        a={'bufferView':self.view(b''.join(pack(*v) for v in values)),'componentType':ct,'count':len(values),'type':typ}
        if bounds:a.update(min=list(map(min,zip(*values))),max=list(map(max,zip(*values))))
        self.doc['accessors'].append(a)
        return len(self.doc['accessors'])-1
    def save(self,path):
        self.buf.extend(bytes((-len(self.buf))%4))
        self.doc['buffers']=[{'byteLength':len(self.buf)}]
        j=json.dumps(self.doc,separators=(',',':')).encode(); j+=b' '*((-len(j))%4)
        path.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(j)+len(self.buf),len(j),0x4e4f534a)+j+struct.pack('<II',len(self.buf),0x004e4942)+self.buf)

def model_data(path):
    name=path.stem.lower(); obj=WORK/(name+'.obj')
    subprocess.run([TOOLS/'rgeom2obj.exe',path,obj.name],cwd=WORK,check=True,stdout=subprocess.DEVNULL)
    mts={}; key=''
    for line in obj.with_suffix('.mtl').read_text(errors='replace').splitlines():
        if line.startswith('newmtl '): key=line[7:]
        if line.startswith('map_Kd '): mts[key]=line[7:]
    raw=path.read_bytes(); records=[]
    for match in re.finditer(re.escape(struct.pack('<3I',36,1,0)),raw):
        start=match.start()
        size=struct.unpack_from('<I',raw,start+12)[0]
        records.extend(struct.iter_unpack('<6fI2f',raw[start+20:start+20+size]))
    faces=defaultdict(list); i=0; group='';material=''
    for line in obj.read_text(errors='replace').splitlines():
        if line.startswith('g '):group=line[2:].strip()
        if line.startswith('usemtl '):material=line[7:].strip()
        if line.startswith('v '):
            assert all(abs(a-b)<.00003 for a,b in zip(map(float,line[2:].split()),records[i][:3])),(name,i)
            i+=1
        if line.startswith('f ') and 'lod' not in group.lower():
            faces[group,material].append(tuple(int(s.split('/')[0])-1 for s in line.split()[1:]))
    assert i==len(records),(name,i,len(records))
    return records,faces,mts

@lru_cache(None)
def texture(path):
    dds=WORK/(path.stem+'.dds')
    subprocess.run([TOOLS/'xbmpconverter.exe',path,dds],cwd=WORK,check=True,stdout=subprocess.DEVNULL)
    img=Image.open(dds).convert('RGBA')
    if '[rgba]' not in path.stem.lower():img=img.convert('RGB')
    buf=io.BytesIO();img.save(buf,format='PNG');return buf.getvalue()

def add_geometry(scene,path,skeleton_count,bilbo=False):
    records,parts,mts=model_data(path); primitives=[];mat_ids={};tex_ids={}
    for (group,material),faces in parts.items():
        if not faces:continue
        if material not in mat_ids:
            tx=mts.get(material)
            if not tx: raise ValueError((path,material,'untextured'))
            dirs=[path.parent,LEVEL,COMMON/'BILBO',COMMON/'PROPS',COMMON/'CHARACTERS']
            src=next((d/tx for d in dirs if (d/tx).is_file()),None)
            if src is None:raise FileNotFoundError(tx)
            if tx not in tex_ids:
                tex_ids[tx]=len(scene.doc['textures'])
                scene.doc['images'].append({'bufferView':scene.view(texture(src)),'mimeType':'image/png','name':Path(tx).stem})
                scene.doc['textures'].append({'source':tex_ids[tx]})
            mat_ids[material]=len(scene.doc['materials'])
            scene.doc['materials'].append({'name':material,'doubleSided':True,
                'alphaMode':'MASK' if '[rgba]' in tx.lower() else 'OPAQUE',
                'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':.9,'baseColorTexture':{'index':tex_ids[tx]}}})
        verts=sorted({i for face in faces for i in face}); remap={v:i for i,v in enumerate(verts)}
        rows=[records[i] for i in verts]; assert max(v[6] for v in rows)<skeleton_count
        attrs={'POSITION':scene.acc([[x*SCALE for x in v[:3]] for v in rows],'VEC3','f',True),
               'NORMAL':scene.acc([v[3:6] for v in rows],'VEC3','f'),
               'TEXCOORD_0':scene.acc([(v[7],v[8]) for v in rows],'VEC2','f'),
               'JOINTS_0':scene.acc([(v[6],0,0,0) for v in rows],'VEC4','u'),
               'WEIGHTS_0':scene.acc([(1,0,0,0)]*len(rows),'VEC4','f')}
        primitives.append({'attributes':attrs,'indices':scene.acc([(remap[i],) for face in faces for i in face],'SCALAR','u'),
                           'material':mat_ids[material], 'extras':{'sourceGroup':group}})
    scene.doc['meshes']=[{'name':path.stem,'primitives':primitives}]

def animation(scene,path,clip,bonemap,bind,braced_stance=False):
    name,frames,rs,ts=read_clip(path,clip)
    names=[clean_name(j[3]).strip().lower() for j in sections(path)['parsed']['joints']]
    if braced_stance:
        # pole_ready is a running cycle. Its upper body prepares the staff while
        # idle_weapon supplies the standing pelvis and planted legs at zero speed.
        _,_,upper_q,upper_p=read_clip(path,'pole_ready')
        frame=5
        rs=[keys if index==0 or '_leg_' in names[index] else [upper_q[index][frame]]*frames
            for index,keys in enumerate(rs)]
        ts=[keys if index==0 or '_leg_' in names[index] else [upper_p[index][frame]]*frames
            for index,keys in enumerate(ts)]
        name='pole_ready_stand'
    channels=[]; samplers=[]
    time=scene.acc([(i/30,) for i in range(frames)],'SCALAR','f',True)
    for index in range(len(rs)):
        bone=bonemap.get(names[index])
        if bone is None:continue
        for key,vals in [('rotation',rs[index]),('translation',ts[index])]:
            if key=='translation':
                if bone==0 and path.name.upper() in ('TROLLBERTANIMS.CHARANIM','TROLLWILLIAMANIMS.CHARANIM','TROLLTOMANIMS.CHARANIM'):
                    # This root is the pelvis. The rest pose cannot substitute for its
                    # seated height. Locomotion advances the actor in the patrol script.
                    vals=[[v*100*SCALE for v in frame] for frame in vals]
                    if name.casefold() in ('walk','walkalert','run'):
                        first,last=vals[0],vals[-1]
                        vals=[[x-(last[0]-first[0])*i/(frames-1),y,z-(last[2]-first[2])*i/(frames-1)]
                              for i,(x,y,z) in enumerate(vals)]
                elif bone==0 and name!='IdleConversation':
                    if path.name.upper()!='BILBOPCANIMS.CHARANIM':continue
                    from ch01_bilbo_gaits import GROUND, CLIMB, relative_root
                    if name not in GROUND|CLIMB and not braced_stance:continue
                    vals=relative_root(name,vals,bind[bone])
                else:
                    vals=[[v*100*SCALE for v in fr] for fr in vals]
                if all(max(abs(x-y) for x,y in zip(fr,bind[bone]))<.0002 for fr in vals):continue
            if key=='rotation' and bone==0 and name in ('ch1cin1_bilbo_Intro','ch1cin1_gandalf_Intro'):
                vals=[vals[0]]*len(vals)  # the intro controller applies the changing rotation to the actor
            if key=='rotation' and all(sum(v*v for v in fr[:3])<1e-8 for fr in vals):continue
            sample_time=time
            if frames>2 and all(v==vals[0] for v in vals[1:]):
                vals=[vals[0],vals[0]]
                sample_time=scene.acc([(0,),((frames-1)/30,)],'SCALAR','f',True)
            channels.append({'sampler':len(samplers),'target':{'node':bone,'path':key}})
            samplers.append({'input':sample_time,'output':scene.acc(vals,'VEC4' if key=='rotation' else 'VEC3','f')})
    # Minnows have only root movement. Preserve duration even for a stationary pose.
    if not channels:
        channels=[{'sampler':0,'target':{'node':0,'path':'rotation'}}]
        samplers=[{'input':time,'output':scene.acc(rs[0],'VEC4','f')}]
    scene.doc['animations'].append({'name':name,'channels':channels,'samplers':samplers})

def export_model(path,base,clips):
    scene=Scene(); s=sections(base); names=[]; inv=[]; bind=[]
    for idx,(j,raw) in enumerate(zip(s['parsed']['joints'],s['raw']['joints'])):
        name=clean_name(j[3]).strip();names.append(name.lower()); raw=bytes(raw)
        pos=[x*SCALE for x in struct.unpack_from('<3f',raw,40)]
        inv_mat=list(struct.unpack_from('<16f',raw,64))
        inv_mat[12:15]=[x*SCALE for x in inv_mat[12:15]]
        inv.append(inv_mat);bind.append(pos)
        scene.doc['nodes'].append({'name':name,'translation':pos})
        if j[1]!=65535:scene.doc['nodes'][j[1]].setdefault('children',[]).append(idx)
    assert len(set(names))==len(names),(path,names)
    scene.doc['skins'].append({'joints':list(range(len(names))),'inverseBindMatrices':scene.acc(inv,'MAT4','f'),'skeleton':0})
    scene.doc['nodes'].append({'name':'CharacterMesh','mesh':0,'skin':0})
    scene.doc['scenes']=[{'nodes':[0,len(names)]}]
    add_geometry(scene,path,len(names))
    bonemap={n:i for i,n in enumerate(names)}
    for src,clip in sorted(clips):
        animation(scene,src,clip,bonemap,bind)
        if src.name.upper()=='BILBOPCANIMS.CHARANIM' and clip=='idle_weapon':
            animation(scene,src,clip,bonemap,bind,braced_stance=True)
    scene.save(DEST/(path.stem.lower()+'.glb'))

def main():
    WORK.mkdir(exist_ok=True); DEST.mkdir(exist_ok=True)
    actors=read_layers(); models=defaultdict(set); bases={}
    for r in actors:
        if r['scope']=='legacy_multiplayer_proxy':continue
        geom=LEVEL/(r['model']+'.NPCGEOM')
        src=COMMON/'CHARACTERS'/(FAMILIES[r['creature']]+'ANIMS.CHARANIM')
        if r['idle'].upper()=='NONE':r['idle']='Idle'
        models[geom].add((src,r['idle']))
        bases[geom]=src
        if r['creature'].startswith('Hobbit'):
            models[geom].add((src,'Walk'));models[geom].add((src,'Conversation'))
        if r['name']=='Hobbit_Sandyman':models[geom].add((src,'SandymanSaws'))
        if r['name']=='Hobbit_Hobart':models[geom].add((src,'HobartShears'))
        if r['name']=='Gandolf':
            models[geom].update([(LEVEL/'CHAR_GANDALF_BIND.ANIM','ch1cin1_gandalf_Intro'),(src,'IdleConversation')])
    geom=COMMON/'BILBO/BILBO.NPCGEOM'
    bases[geom]=LEVEL/'BILBO.ANIM'
    models[geom]={(bases[geom],'ch1cin1_bilbo_Intro')}
    models[geom].update((COMMON/'BILBO/BILBOPCANIMS.CHARANIM',clip) for clip in ('idle_no_weapon','walk_no_weapon','run_no_weapon','jump_begin_no_weapon','jump_end_no_weapon','idle_weapon','walk_weapon','run_weapon','jump_begin_weapon','jump_end_weapon'))
    chapter={'HOBBITKID':'HOBBIT_KID_BIND.ANIM','DWARF':'CHAR_DWARF_BIND.ANIM','CHICKEN':'CHICKEN_BIND.ANIM','GANDALF':'CHAR_GANDALF_BIND.ANIM'}
    for model,source in bases.items():
        def add_library(library):
            known={n.casefold() for _,n in models[model]}
            for a in sections(library)['parsed']['anims']:
                name=clean_name(a[0])
                if name and name.casefold() not in known:
                    models[model].add((library,name))
        family_sources={src for src,_ in models[model]}
        for src in sorted(family_sources):
            add_library(src)
            family=src.stem.removesuffix('ANIMS')
            if family in chapter:
                add_library(LEVEL/chapter[family])
    # Sorted deterministically. Error if any required mesh, material or track is missing.
    for geom,clips in sorted(models.items()):
        print(geom.stem,len(clips),flush=True);export_model(geom,bases[geom],clips)
    (DEST/'placements.json').write_text(json.dumps(actors,ensure_ascii=False,indent=2),encoding='utf8')
    print('Exported',len(actors),'placements,',len(models),'native skinned models')
if __name__=='__main__': main()

