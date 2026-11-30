"""Extract native PC Troll-hole layers and assets into a chapter-specific cache."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import json, re, sys, struct, subprocess
import ch01_world_export as terrain

ROOT=terrain.ROOT
LEVEL=ROOT/"Levels/CH02A_TROLLHOLE"
CACHE=ROOT/"work/ch02a_extract"
DATA=ROOT/"GodotPrototype/campaign/ch02a_data"
RES="res://campaign/ch02a_data/"

def layers():
    raw=CACHE/"layers"
    raw.mkdir(parents=True,exist_ok=True)
    def decode(source):
        dst=raw/(source.name+".json")
        if not dst.exists() or source.stat().st_mtime>dst.stat().st_mtime:
            subprocess.run([terrain.TOOLS/"exporttool.exe","-json","-d",source,dst],check=True,capture_output=True)
        return source.stem,json.loads(dst.read_text(encoding="latin1"))
    files=[f for f in sorted(LEVEL.glob("*.EXPORT")) if f.stat().st_size]
    with ThreadPoolExecutor(4) as pool:return dict(pool.map(decode,files))

def write(file,data):
    DATA.mkdir(parents=True,exist_ok=True)
    (DATA/file).write_text(json.dumps(data,ensure_ascii=False,separators=(",",":")),encoding="utf8")


def world(tables):
    cache=CACHE/"geometry"
    cache.mkdir(parents=True,exist_ok=True)
    for folder in ("meshes","textures"):(DATA/folder).mkdir(parents=True,exist_ok=True)
    terrain.CACHE,terrain.OUT,terrain.LEVEL=cache,DATA,LEVEL
    terrain.SOURCE={p.name.lower():p for base in (ROOT/"Common",LEVEL) for p in base.rglob("*") if p.suffix.lower() in (".rgeom",".tree",".xbmp")}
    shapes,objects,walls,motions={},[],[],set()
    reference={}
    for other in [ROOT/"GodotPrototype/ch01_world/world.json",DATA.parent/"ch02_data/world.json"]:
        reference.update(json.loads(other.read_text(encoding="utf8"))["assets"])
    for layer,sections in tables.items():
        for i,section in enumerate(sections):
            kind=section["name"]
            for r in section["rows"]:
                if kind=="Wall" and r.get("ApplyToBilbo:d"):
                    walls.append(dict(guid=r["GUID:s"],layer=layer,name=r["Name:s"],p=r["Pos:fff"],r=r["Rot:fff"],half=r["Size:fff"]))
                if kind not in terrain.KINDS:continue
                key=Path(r.get("HighLOD:s",r.get("Resource:s",r.get("GeometryResource:s","")))).name.lower()
                if key not in terrain.SOURCE:continue
                if layer.endswith("_LOD") or layer=="MIRK_AREA1_CC_INSTANCES":continue
                row=dict(guid=r["GUID:s"],layer=layer,name=r.get("ObjName:s",r.get("Name:s","")),kind=kind,asset=key,
                    p=r.get("Pos:fff",r.get("InitialPos:fff",[0,0,0])),r=r.get("Orient:fff",r.get("Orientation:fff",[0,0,0])),
                    s=r.get("Scale:fff",[1,1,1]),active=not r.get("IsHidden:d"),collision=not r.get("DoesNotCollide:d") and kind not in ("Pickup","TreeLeafCluster","Skybox"))
                if kind=="PlaySurface" and i+1<len(sections) and sections[i+1]["name"]=="VertColors":
                    shapes.setdefault(key,[v["Color:dddd"] for v in sections[i+1]["rows"]])
                if kind=="Pickup":row.update(spin=bool(r.get("RotatesSlowly:d")),bob=bool(r.get("BobsSlowly:d")))
                motion=r.get("AnimationResource:s","").lower()
                if motion and r.get("IsMovingPlatform:d"):
                    row.update(motion=motion,speed=r.get("AnimSpeed_:f",1),offset=r.get("AnimOffset_:f",0));motions.add(motion)
                objects.append(row)
    objects.extend(r for r in terrain.clutter_rows() if r["asset"] in terrain.SOURCE)
    keys=sorted(set(r["asset"] for r in objects));assets={};refs=set()
    def process(key):
        if key in reference and (key.startswith(("inst_couragepoint","coinpickup","coinbag","stonepile","health","savepedestal","skeletonkey")) or terrain.SOURCE[key].is_relative_to(ROOT/"Common")):
            return key,(reference[key],set())
        data=terrain.write_glb(terrain.SOURCE[key],shapes.get(key,[]))
        if data is None:return key,({},set())
        vertices,triangles,textures,_=data
        return key,(dict(path=RES+"meshes/"+terrain.slug(Path(key).stem)+".glb",vertices=vertices,triangles=triangles),set(textures))
    with ThreadPoolExecutor(5) as pool:
        for k,(rec,textures) in pool.map(process,keys):
            if rec:assets[k]=rec
            refs.update(tx for tx in textures if tx in terrain.SOURCE)
        list(pool.map(terrain.texture_png,sorted(refs)))
    objects=[r for r in objects if r["asset"] in assets]
    tracks=terrain.motion_tracks(motions,periodic=True)
    write("world.json",dict(assets=assets,objects=objects,walls=walls,motion=tracks))
    print(f"{len(objects)} placements, {len(walls)} barriers, {len(assets)} original models, {len(refs)} level textures, {len(tracks)} moving mesh tracks",flush=True)

if __name__=="__main__":
    tables=layers()
    if "--world" in sys.argv:world(tables)
# Regenerate the sky independently when terrain is already cached.
if __name__=="__main__" and "--sky" in sys.argv:
    terrain.CACHE,terrain.OUT,terrain.LEVEL=CACHE/"geometry",DATA,LEVEL
    terrain.SOURCE={p.name.lower():p for base in (ROOT/"Common",LEVEL) for p in base.rglob("*") if p.suffix.lower() in (".rgeom",".tree",".xbmp")}
    rec=next(r for s in tables["CH02A_SKYBOX"] if s["name"]=="Skybox" for r in s["rows"])
    key=rec["GeometryResource:s"].lower()
    vertices,triangles,textures,_=terrain.write_glb(terrain.SOURCE[key],[])
    for t in textures:
        if t in terrain.SOURCE:terrain.texture_png(t)
    manifest=json.loads((DATA/"world.json").read_text())
    manifest["objects"]=[r for r in manifest["objects"] if r["layer"] not in ("CH02A_SKYBOX","MIRK_AREA1_CC_INSTANCES")]
    manifest["assets"][key]=dict(path=RES+"meshes/"+terrain.slug(Path(key).stem)+".glb",vertices=vertices,triangles=triangles)
    manifest["objects"].append(dict(guid=rec["GUID:s"],layer="CH02A_SKYBOX",kind="Skybox",name=rec["Name:s"],p=rec["Pos:fff"],r=rec["Orient:fff"],s=rec["Scale:fff"],active=True,collision=False,asset=key))
    write("world.json",manifest)
    print("Native sky",key,len(textures),"textures")
