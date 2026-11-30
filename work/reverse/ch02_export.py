"""Rebuild the playable Roast Mutton map from the installed PC game."""
import json
import re
import struct
import subprocess
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import ch01_world_export as terrain
from ch02_terrain_export import NativeBlend, write_vertex_lighting, platform_hull
import ch01_actors_export as rigs
from functools import lru_cache

ROOT=terrain.ROOT
LEVEL=ROOT/'Levels/CH02_ROASTMUTTON'
DATA=ROOT/'GodotPrototype/campaign/ch02_data'
CACHE=ROOT/'work/ch02_extract'/LEVEL.name
RES='res://campaign/ch02_data/'
FAMILIES=dict(Dwarf='DWARF',Pony='PONY',TrollBert='TROLLBERT',TrollWilliam='TROLLWILLIAM',
              TrollTom='TROLLTOM',Wallet='WALLET',ThornPod='POD',Wolf='WOLF',
              BasicWaterLeaper='WATERLEAPER', FireFlies='FIREFLIES')

def layers():
    CACHE.mkdir(parents=True,exist_ok=True)
    tables={}
    for f in sorted(LEVEL.glob('*.EXPORT')):
        if not f.stat().st_size: continue
        dest=CACHE/(f.name+'.json')
        if not dest.exists() or dest.stat().st_mtime<f.stat().st_mtime:
            subprocess.run([terrain.TOOLS/'exporttool.exe','-json','-d',f,dest],check=True,capture_output=True)
        tables[f.stem]=json.loads(dest.read_text(encoding='latin1'))
    return tables

def write(name,data):
    DATA.mkdir(parents=True,exist_ok=True)
    (DATA/name).write_text(json.dumps(data,separators=(',',':'),ensure_ascii=False),encoding='utf8')

def sight_walls(tables):
    """Only differences from the world's Bilbo collision layer are needed for sight."""
    sight_only=[]
    movement_only=[]
    for sections in tables.values():
        for section in sections:
            if section['name']!='Wall':continue
            for row in section['rows']:
                blocks_sight=bool(row['BlocksSight:d'])
                blocks_player=bool(row['ApplyToBilbo:d'])
                if blocks_sight and not blocks_player:
                    sight_only.append(dict(p=row['Pos:fff'],r=row['Rot:fff'],half=row['Size:fff']))
                elif blocks_player and not blocks_sight:
                    movement_only.append(row['GUID:s'])
    write('sight_walls.json',dict(sight_only=sight_only,movement_only=movement_only))

def world(tables):
    terrain.CACHE=CACHE/'static';terrain.OUT=DATA;terrain.LEVEL=LEVEL
    for folder in (terrain.CACHE,DATA/'meshes',DATA/'textures'):folder.mkdir(parents=True,exist_ok=True)
    terrain.SOURCE={p.name.lower():p for folder in (ROOT/'Common',LEVEL) for p in folder.rglob('*')
                    if p.suffix.lower() in ('.rgeom','.tree','.xbmp')}
    objects=[];walls=[];water=[];colors={};moving=set();placed_lights=[]
    for layer,sections in tables.items():
        for i,s in enumerate(sections):
            kind=s['name']
            for r in s['rows']:
                if kind=='Wall' and r.get('ApplyToBilbo:d'):
                    walls.append(dict(guid=r['GUID:s'],layer=layer,name=r['Name:s'],p=r['Pos:fff'],r=r['Rot:fff'],half=r['Size:fff']))
                if kind not in terrain.KINDS: continue
                key=Path(r.get('HighLOD:s',r.get('Resource:s',r.get('GeometryResource:s','')))).name.lower()
                if key not in terrain.SOURCE: continue
                active=not r.get('IsHidden:d') and layer not in ('AREA4_PLATFORMS_FLOAT','AREA4_WATERFALL') and not layer.endswith('_LOD')
                row=dict(guid=r['GUID:s'],layer=layer,name=r.get('ObjName:s',r.get('Name:s','')),kind=kind,asset=key,
                    p=r.get('Pos:fff',r.get('InitialPos:fff',[0,0,0])),r=r.get('Orient:fff',r.get('Orientation:fff',[0,0,0])),
                    s=r.get('Scale:fff',[1,1,1]),active=bool(active),collision=not r.get('DoesNotCollide:d') and kind not in ('Pickup','Skybox','TreeLeafCluster'))
                if kind=='PlaySurface' and i+1<len(sections) and sections[i+1]['name']=='VertColors':
                    colors.setdefault(key,[v['Color:dddd'] for v in sections[i+1]['rows']])
                if kind=='RigidInstance' and NativeBlend.candidate(key) and i+1<len(sections) and sections[i+1]['name']=='VertColors':
                    vertex_lights=[v['Color:dddd'] for v in sections[i+1]['rows']]
                    colors.setdefault(key,vertex_lights)
                    row['light_row']=len(placed_lights)
                    placed_lights.append(vertex_lights)
                if kind=='Pickup':row.update(spin=bool(r.get('RotatesSlowly:d')),bob=bool(r.get('BobsSlowly:d')))
                if layer=='AREA4_PLATFORMS_FLOAT':row['collision']=True
                motion=r.get('AnimationResource:s','').lower()
                if (r.get('IsMovingPlatform:d') or 'platform' in motion) and motion:
                    row.update(motion=motion,speed=r.get('AnimSpeed_:f',1),offset=r.get('AnimOffset_:f',0));moving.add(motion)
                objects.append(row)
    objects.extend(v for v in terrain.clutter_rows() if v['asset'] in terrain.SOURCE)
    keys=sorted({v['asset'] for v in objects});textures=set();assets={}
    def convert(k):
        source=terrain.SOURCE[k]
        blend=NativeBlend(source) if NativeBlend.candidate(k) else None
        if blend and not blend.layers:blend=None
        # Sluice foam and the opacity mask have separate UVs in the PC RGEOM.
        water_uv=NativeBlend(source) if k.startswith("rm_playsurface_final_mainhall_waterfall_billows") else None
        return terrain.write_glb(source,colors.get(k,[]),water_uv or blend),blend
    with ThreadPoolExecutor(5) as pool:
        for k,(asset,blend) in zip(keys,pool.map(convert,keys)):
            if not asset:continue
            verts,tris,refs,_=asset
            assets[k]=dict(path=RES+'meshes/'+terrain.slug(Path(k).stem)+'.glb',vertices=verts,triangles=tris)
            if k.startswith(("rm_floating_platform", "rm_wpool_platform")):
                assets[k]["collision_hull"]=platform_hull(terrain.SOURCE[k])
            if blend:
                assets[k]["native_mix"]={name:[RES+"textures/"+terrain.slug(Path(n).stem)+".png" for n in names]
                                        for name,names in blend.layers.items()}
            textures.update(n for n in refs if n in terrain.SOURCE)
        textures.update(['water.xbmp','watergloss.xbmp','lvl_roastmutton_waterref[rgb].xbmp'])
        list(pool.map(terrain.texture_png,sorted(textures)))
    write_vertex_lighting(placed_lights, DATA/'textures'/'rock_vertexlight.png')
    for row in objects:
        if "light_row" in row and "native_mix" not in assets.get(row["asset"], {}):
            del row["light_row"]
    original=json.loads((ROOT/'GodotPrototype/ch01_world/world.json').read_text(encoding='utf8'))['assets']
    for key in assets.keys() & original.keys():
        if key.startswith(('inst_couragepoint_','coinpickup','coinbag.')):assets[key]=original[key]
    objects=[o for o in objects if o['asset'] in assets]
    write('world.json',dict(assets=assets,objects=objects,walls=walls,water=water,motion=terrain.motion_tracks(moving,periodic=True)))
    print(len(objects),'placements,',len(assets),'meshes,',len(textures),'textures; barriers',len(walls))

@lru_cache(None)
def skin_mesh(path):
    obj=rigs.WORK/(path.stem.lower()+'.obj')
    subprocess.run([terrain.TOOLS/'rgeom2obj.exe',path,obj.name],cwd=rigs.WORK,check=True,capture_output=True)
    raw=path.read_bytes(); vertices=[];palette=[];faces=defaultdict(list);materials={}
    for match in re.finditer(rb'(?:\x1c|\x24)\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00',raw):
        offset=match.start();stride,_,_,size,_=struct.unpack_from('<5I',raw,offset)
        if size==0 or size%stride or offset+20+size>len(raw):continue
        page=raw[offset+20:offset+20+size]
        if stride==36:
            weights=list(struct.iter_unpack('<5I4f',page))
            if all(1<=w[0]<=4 and abs(sum(w[5:])-1)<.002 for w in weights):
                palette=weights
                continue
            vertices.extend(struct.iter_unpack('<6fI2f',page))
        else: vertices.extend((*v,0.,0.) for v in struct.iter_unpack('<6fI',page))
    for line in obj.with_suffix('.mtl').read_text(errors='replace').splitlines():
        if line.startswith('newmtl '):mat=line[7:]
        if line.startswith('map_Kd '):materials[mat]=line[7:].strip()
    index=0
    for line in obj.read_text(errors='replace').splitlines():
        if line.startswith('g '): group=line[2:].strip()
        if line.startswith('usemtl '): mat=line[7:].strip()
        if line.startswith('v '):
            assert max(abs(a-b) for a,b in zip(map(float,line[2:].split()),vertices[index][:3]))<.001,(path,index)
            index+=1
        if line.startswith('f ') and 'lod' not in group.lower() and 'orientation' not in group.lower():
            faces[group,mat].append(tuple(int(s.split('/')[0])-1 for s in line.split()[1:]))
    assert index==len(vertices)
    weights=[(list(palette[v[6]][1:5]),list(palette[v[6]][5:])) if palette else ([v[6],0,0,0],[1,0,0,0]) for v in vertices]
    mapped=[(*v[:6],j[0],*v[7:]) for v,(j,_) in zip(vertices,weights)]
    return mapped,faces,materials,weights

def actors(tables):
    scales=rigs.creature_scales()
    rigs.WORK=CACHE/'actors';rigs.DEST=DATA/'actors';rigs.LEVEL=LEVEL
    for f in (rigs.WORK,rigs.DEST):f.mkdir(exist_ok=True,parents=True)
    original_geometry=rigs.add_geometry
    rigs.model_data=lambda p: skin_mesh(p)[:3]
    def add_weighted_geometry(scene,path,count):
        original_geometry(scene,path,count)
        _,parts,_,weights=skin_mesh(path)
        for primitive,faces in zip(scene.doc['meshes'][0]['primitives'],parts.values()):
            order=sorted({idx for triangle in faces for idx in triangle})
            if not any(weights[j][1][1] for j in order):continue
            attrs=primitive['attributes']
            attrs['JOINTS_0']=scene.acc([weights[j][0] for j in order],'VEC4','u')
            attrs['WEIGHTS_0']=scene.acc([weights[j][1] for j in order],'VEC4','f')
    rigs.add_geometry=add_weighted_geometry
    records=[];clips=defaultdict(set);bases={};sources={}
    for layer,sections in tables.items():
        if layer=='FAKE_HOBBITS':continue
        for i,s in enumerate(sections):
            if s['name']!='NPC':continue
            r=s['rows'][0];creature=r['CreatureType:s'];model=Path(r['GeometryResource:s']).stem.lower()
            if creature not in FAMILIES:continue
            src=ROOT/'Common/CHARACTERS'/(FAMILIES[creature]+'ANIMS.CHARANIM');base=LEVEL/(model+'.npcgeom')
            if not base.exists() or not src.exists(): continue
            bases[model]=src;sources[model]=base
            known={rigs.clean_name(a[0]) for a in rigs.sections(src)['parsed']['anims']}
            idle=sections[i+1]['rows'][0].get('IdleAnim:s','Idle')
            if idle not in known:idle=next((k for k in sorted(known) if 'idle' in k.lower()),sorted(known)[0])
            selected={k for k in known if k in (idle,'Walk','Run','Attack','Conversation','Bite','MeleeAttack','Hit','Death','Sniff','Alert')}
            if creature in ("Wolf","BasicWaterLeaper","ThornPod","TrollBert","TrollWilliam","TrollTom"):
                selected.update(known - {"HeadTracking"})
            clips[model].update((src,k) for k in selected)
            records.append(dict(id=r['GUID:s'],name=r['Name:s'],type=creature,scale=scales.get(creature,1.0),model=RES+'actors/'+model+'.glb',idle=idle,
                p=r['Position:fff'],r=r['Rotation:fff'],active=bool(r['DoRender:d']) and not r['Name:s'].startswith('Cin '),
                hp=r['MaxHitPoints:f']))
    ids={r['id']:Path(r['model']).stem for r in records}
    for sections in tables.values():
        for s in sections:
            if not re.fullmatch(r'Action\d+',s['name']) or not s['rows']:continue
            a={k.split('\\')[-1].split(':')[0]:v for k,v in s['rows'][0].items()}
            if a.get('Type')!=2 or a.get('Character') not in ids:continue
            model=ids[a['Character']];src=LEVEL/a['AnimGroup'] if a.get('AnimGroup') else bases[model]
            if src.is_file() and any(rigs.clean_name(anim[0]).casefold()==a['AnimName'].casefold() for anim in rigs.sections(src)['parsed']['anims']):
                clips[model].add((src,a['AnimName']))
    write('actors.json',records)
    for model in sorted(bases):
        if "foes" in sys.argv and not any(w in model for w in ("wolf","leaper","thorn_pod")):continue
        if "trolls" in sys.argv and not any(w in model for w in ("bert","william","tom")):continue
        print(model,len(clips[model]),flush=True)
        rigs.export_model(sources[model],bases[model],clips[model])
        if model in ("wolf_bindpose", "char_leaper_bind"):
            from ch02_root_height import add_height_tracks
            add_height_tracks(rigs.DEST/(model+".glb"), bases[model])

if __name__=='__main__':
    data=layers()
    if {'sight','world'}.intersection(sys.argv): sight_walls(data)
    if 'world' in sys.argv: world(data)
    if {'actors','foes','trolls'}.intersection(sys.argv): actors(data)
    if 'bilbo' in sys.argv:
        rigs.WORK=CACHE/'actors';rigs.DEST=DATA/'actors';rigs.LEVEL=LEVEL
        src=LEVEL/'BILBO.ANIM'
        clips={(src,rigs.clean_name(a[0])) for a in rigs.sections(src)['parsed']['anims'] if rigs.clean_name(a[0])!='LipSync'}
        clips.add((ROOT/'Common/BILBO/BILBOPCANIMS.CHARANIM','idle_no_weapon'))
        rigs.export_model(ROOT/'Common/BILBO/BILBO.NPCGEOM',src,clips)

