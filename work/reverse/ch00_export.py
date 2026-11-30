"""Bake the Dream World mission from the installed game's PC layers and character libraries."""
import collections
import json
import math
import re
import shutil
import struct
import sys
import subprocess
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import ch01_actors_export as actors
import ch01_world_export as world

ROOT=actors.ROOT
SOURCE=ROOT/'Levels/CH00_DREAMWORLD'
DEST=ROOT/'GodotPrototype/campaign/ch00'
CACHE=ROOT/'work/ch00_cache'

def prepare_sources(level, out, cache):
    """Configure the existing PC mesh and animation exporters for a separate chapter."""
    for folder in (out/'meshes',out/'textures',out/'actors',cache):
        folder.mkdir(exist_ok=True,parents=True)
    world.CACHE=cache
    world.OUT=out
    world.LEVEL=level
    world.SOURCE={p.name.lower():p for root in (ROOT/'Common',level) for p in root.rglob('*') if p.suffix.lower() in ('.rgeom','.tree','.xbmp')}
    actors.WORK=cache
    actors.LEVEL=level
    actors.DEST=out/'actors'

def layers():
    entries={}
    for p in sorted(SOURCE.glob('*.EXPORT')):
        local=CACHE/p.name
        if not local.exists() or local.read_bytes()!=p.read_bytes() or not Path(str(local)+'.json').exists():
            shutil.copyfile(p,local)
            subprocess.run([actors.TOOLS/'exporttool.exe','-json','-d',local],cwd=CACHE,check=True,stdout=subprocess.DEVNULL)
        entries[p.stem]=json.loads(Path(str(local)+'.json').read_bytes().decode('utf8','replace'))
    return entries

def terrain_materials(source):
    from ch02_terrain_export import NativeBlend
    blend = NativeBlend(source, rb"(Lvl_Cburst_(?:rockground|gground)_mix)\x00")
    # Single-texture surfaces share vertices with the prelit blend surfaces.
    # Keeping their source material IDs prevents merging rock and rock/soil.
    for slot in ("Lvl_Cburst_rock03", "Lvl_Cburst_ground04a", "Lvl_Cburst_ground05"):
        if slot.encode("ascii") + b"\0" in blend.raw:
            blend.layers[slot] = [slot.lower() + "[d].xbmp"] * 2
    return blend

class PlacedLighting:
    # Preserve the original vertex number through glTF indexing. These rigid
    # meshes use a single diffuse map and do not require a second UV layout.
    instanced = True
    layers = {}
    def second_uvs(self, positions, first_uvs):
        return first_uvs

def architecture(key):
    return key.startswith(("cb_brkn_", "cb_platform", "cb_burnt_tree", "cb_wood_baracade", "cb_baracade"))

def export_terrain(data):
    from ch02_terrain_export import write_vertex_lighting
    material_table = {}
    light_rows, row_ids, archive, textures = [], {}, set(), set()
    for sections in data.values():
        for index, section in enumerate(sections):
            if section["name"] not in ("RigidInstance","PlaySurface"): continue
            row = section["rows"][0]
            rigid = row.get("GeometryResource:s", "").lower()
            if section["name"] == "RigidInstance":
                if not architecture(rigid) or index+1 >= len(sections): continue
                palette = sections[index+1]
                if palette["name"] != "VertColors": continue
                colours = [v["Color:dddd"] for v in palette["rows"]]
                if not colours: continue
                if rigid not in archive:
                    result = world.write_glb(world.SOURCE[rigid], colours, PlacedLighting())
                    if not result or result[0] != len(colours): raise ValueError(rigid+" color/vertex count mismatch")
                    archive.add(rigid)
                    textures.update(result[2])
                row_ids[row["GUID:s"]] = len(light_rows)
                light_rows.append(colours)
                continue
            key = row.get("Resource:s", "").lower()
            if not key.startswith("cb_newplaysurface_"): continue
            source = world.SOURCE[key]
            blend = terrain_materials(source)
            palette = sections[index + 1]
            if palette["name"] != "VertColors": raise ValueError(key + " missing vertex lighting")
            colours = [v["Color:dddd"] for v in palette["rows"]]
            result = world.write_glb(source, colours, blend)
            if not result or result[0] != len(colours): raise ValueError(key + " color/vertex count mismatch")
            archive.add(key)
            textures.update(result[2])
            for name, files in blend.layers.items():
                material_table[name] = [world.slug(Path(f).stem) + ".png" for f in files]
    write_vertex_lighting(light_rows, DEST / "textures" / "architecture_vertexlight.png")
    (DEST / "terrain.json").write_text(json.dumps({"slots":material_table,"rows":row_ids},indent=2),encoding="utf8")
    return archive, {name for name in textures if name in world.SOURCE}

def objects(data):
    rows=[]; walls=[]; colors={}; missing=set()
    for layer,sections in data.items():
        if layer.startswith('FAKE_'):continue
        for idx,g in enumerate(sections):
            for row in g['rows']:
                k=g['name']
                if k=='Wall' and row.get('ApplyToBilbo:d'):
                    walls.append([row['GUID:s'],row['Pos:fff'],row['Rot:fff'],row['Size:fff']])
                if k not in world.KINDS:continue
                key=Path(row.get('HighLOD:s',row.get('Resource:s',row.get('GeometryResource:s','')))).name.lower()
                if not key:continue
                if key not in world.SOURCE:
                    missing.add(key);continue
                if key not in colors and idx+1<len(sections) and sections[idx+1]['name']=='VertColors':
                    colors[key]=[r['Color:dddd'] for r in sections[idx+1]['rows']]
                rows.append({'guid':row['GUID:s'],'asset':key,'kind':k,'layer':layer,'p':row.get('Pos:fff',row.get('InitialPos:fff',[0,0,0])),
                             'r':row.get('Orient:fff',row.get('Orientation:fff',[0,0,0])),'s':row.get('Scale:fff',[1,1,1]),
                             'on':not bool(row.get('IsHidden:d',0)),'collide':not bool(row.get('DoesNotCollide:d',0)) and k not in ('Skybox','Pickup'),
                             'name':row.get('Name:s',''),'anim':row.get('AnimationResource:s','')})
    keys=sorted({r['asset'] for r in rows})
    prelit,textures=export_terrain(data)
    def bake(k):
        if k in prelit:
            return None  # Written separately with the full prelit material table.
        if k == "cb_skybox_cloud01.rgeom":
            from ch02_terrain_export import NativeBlend
            return world.write_glb(world.SOURCE[k], colors.get(k, []), NativeBlend(world.SOURCE[k]))
        return world.write_glb(world.SOURCE[k],colors.get(k,[]))
    with ThreadPoolExecutor(4) as pool:
        for k,x in zip(keys,pool.map(bake,keys)):
            if x:textures.update(t for t in x[2] if t in world.SOURCE)
    textures.update(['lvl_cburst_cloud01[d].xbmp','lvl_cburst_cloudmask[m].xbmp'])
    with ThreadPoolExecutor(4) as pool:list(pool.map(world.texture_png,sorted(textures)))
    print(len(rows),'objects',len(keys),'meshes',len(textures),'textures; unresolved:',missing,flush=True)
    return rows,walls

def destructibles(data):
    objects={}
    for layer, sections in data.items():
        barricades = {}
        barrels = {}
        for index, section in enumerate(sections):
            if section['name'] != 'RigidInstance': continue
            for r in section['rows']:
                if not r.get('Destructible:d'):
                    continue
                guid = r['GUID:s']
                effect = Path(r['DestructGeom:s']).stem.lower()
                scripted = not bool(r['DestructibleByBilbo:d'])
                if layer == 'CH00_INST_BAL1' and effect == 'barricade_destructable_ani':
                    barricades[guid] = r['Pos:fff']
                elif not r.get('PainOnDestroy:d') and scripted:
                    continue
                if scripted and r.get('PainOnDestroy:d'):
                    barrels[guid] = r['Pos:fff']
                objects[guid] = {'effect': effect, 'explodes': bool(r['PainOnDestroy:d']), 'scripted': scripted}
                if index + 1 < len(sections) and sections[index+1]['name'] == 'VertColors':
                    lights=[vertex['Color:dddd'] for vertex in sections[index+1]['rows']]
                    if lights:
                        objects[guid]['debris_light']=[round(sum(pixel[j] for pixel in lights)/len(lights)) for j in range(3)]
        if barrels:
            spike = SOURCE / 'CB_SPIKE.ANIM'
            clip = actors.sections(spike)
            raw = spike.read_bytes()
            start = clip['offset']['audios']
            count = clip['header']['num_audios']
            events = [raw[pos:pos+348] for pos in range(start, start+348*count, 348)]
            # Original event frames are indexed from the start of the 30 Hz clip.
            contact = min(struct.unpack_from('<I', e, 72)[0] for e in events if e[4:36].split(b'\0')[0] == b'Pain')
            for keg in barrels:
                objects[keg]['spike_contact_frame'] = contact
        # Three scripted powder kegs line the seven breakable sections in Bal1.
        # Attribute each section to the closest explosion along the barrier.
        for guid, at in barricades.items():
            objects[guid]['blast_source'] = min(barrels, key=lambda keg: math.dist(at, barrels[keg]))
    return objects

def bag_lights(layers):
    return [section['rows'][0] for section in layers['BAGEND_LIGHTS1'] if section['name'] in ('Light','FXObject')]

def export_actors(data):
    from ch00_body_motion import retain_body_motion
    table=[];models={}
    scales=actors.creature_scales()
    family={'WarDwarf':'WARDWARF','WarHuman':'WARMANELF','WarElf':'WARMANELF','Goblin Bolg':'GOBBOLG'}
    for layer,sections in data.items():
        if layer.startswith('FAKE_'): continue
        for i,g in enumerate(sections):
            if g['name']!='NPC':continue
            r=g['rows'][0];p=SOURCE/r['GeometryResource:s'];kind=r['CreatureType:s'];lib=family.get(kind,'GOBLIN')
            base=ROOT/'Common/CHARACTERS'/(lib+'ANIMS.CHARANIM')
            models[p]=base
            table.append({'id':r['GUID:s'],'name':r['Name:s'],'type':kind,'layer':layer,'model':p.stem.lower(),'scale':scales.get(kind,1.0),'p':r['Position:fff'],
                          'r':r['Rotation:fff'],'visible':bool(r['DoRender:d']),'hp':r['MaxHitPoints:f'],'weapon':r['WeaponProp:s'],
                          'idle':sections[i+1]['rows'][0]['IdleAnim:s']})
    for geom,base in models.items():
        clips=[(base,actors.clean_name(a[0])) for a in actors.sections(base)['parsed']['anims']]
        if geom.stem.lower()=='char_critter_warg_bolg_bind':
            source=SOURCE/'CHAR_CRITTER_WARG_BOLG_BIND.ANIM'
            clips.extend((source,'Ch00_Cine02_Bolg') for _ in [0])
        print('actor',geom.stem,len(clips),flush=True)
        actors.export_model(geom,base,set(clips))
        retain_body_motion(DEST/"actors"/(geom.stem.lower()+".glb"),base)
    bilbo=SOURCE/'BILBO.ANIM'
    actors.export_model(ROOT/'Common/BILBO/BILBO.NPCGEOM',bilbo,{(bilbo,'Ch00_Cine01_Bilbo'),(bilbo,'Ch00_Cine03_Bilbo')})
    return table

def cutscenes(sections):
    cams={};scenes={};aims={}
    for i,g in enumerate(sections):
        row=g['rows'][0]
        if g['name']=='CameraPath':
            frames=[]
            for k in sections[i+1]['rows']:
                p=[round((a+k['Pos'+axis+':d']*b/32767)*.017,5) for axis,a,b in zip('XYZ',row['Min:fff'],row['Range:fff'])]
                p=[round(v+off*.017,5) for v,off in zip(p,row['CamPosOffset:fff'])]
                frames.append(p+[round(k['Ori'+axis+':d']/32767,6) for axis in 'XYZW'])
            cams[row['GUID:s']]=frames
            if row['LookatGuid:g']!='00000000_00000000':
                aims[row['GUID:s']]={'id':row['LookatGuid:g'],'offset':[round(n*.017,6) for n in row['LookatOffset:fff']]}
        if g['name']=='Cinema':
            scene={'name':row['ObjName:s'],'duration':row['Duration:f'],'pop_at_end':bool(row['PopAtEnd:d']),'actions':[]}
            scenes[row['GUID:s']]=scene
        if re.fullmatch('Action[0-9]+',g['name']):
            act={k.split('\\')[-1].split(':')[0]:v for k,v in row.items()}
            scene['actions'].append(act)
    roots={}
    for model,path,names in [('bilbo',SOURCE/'BILBO.ANIM',['Ch00_Cine01_Bilbo','Ch00_Cine03_Bilbo']),
        ('bolg',SOURCE/'CHAR_CRITTER_WARG_BOLG_BIND.ANIM',['Ch00_Cine02_Bolg'])]:
        bind=struct.unpack_from('<3f',bytes(actors.sections(path)['raw']['joints'][0]),40)
        for n in names:
            _,_,_,trans=actors.read_clip(path,n)
            roots[n]=[[round((v*100-bind[i])*.017,6)for i,v in enumerate(t)] for t in trans[0]]
    return {'cameras':cams,'scenes':scenes,'roots':roots,'aims':aims}

def main():
    prepare_sources(SOURCE,DEST,CACHE)
    data=layers()
    geom,walls=objects(data)
    zones={r['GUID:s']:r for s in data['CH00_VOLUMES'] if s['name']=='Volume' for r in s['rows']}
    globals=data['CH00_GLOBALS']
    out={'globals':globals[0]['rows'][0],'breakables':destructibles(data),'objects':geom,'walls':walls,'volumes':zones,'rules':{s['name']:s['rows'][0] for s in globals[2:]},'cinema':cutscenes(data['CH00_CINEMAS'])}
    from ch00_routes import goal_lists
    out['routes']=goal_lists(data)
    out['wake_lights']=bag_lights(data)
    out['npcs']=export_actors(data)
    from ch00_melee import bake
    bake()
    (DEST/'source.json').write_text(json.dumps(out,separators=(',',':')),encoding='utf8')
if __name__=="__main__":
    if "--terrain" in sys.argv:
        prepare_sources(SOURCE,DEST,CACHE)
        _, textures = export_terrain(layers())
        with ThreadPoolExecutor(4) as pool: list(pool.map(world.texture_png, sorted(textures)))
    else:
        main()

