"""Bake the CH4 PC level with its own decoder cache and source vertex colours."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json, re, struct, sys

import ch01_world_export as geo
import ch02_export as layers_io

ROOT = geo.ROOT
LEVEL = ROOT / "Levels/CH4_OVERHILL"
OUT = ROOT / "GodotPrototype/campaign/ch04_data"
CACHE = ROOT / "work/ch04_cache"
RES = "res://campaign/ch04_data/"
KINDS = geo.KINDS | {"Breakaway"}

def tables():
    layers_io.LEVEL, layers_io.CACHE = LEVEL, CACHE / "layers"
    return layers_io.layers()

def write(name, data):
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / name).write_text(json.dumps(data, ensure_ascii=False, separators=(",",":")), encoding="utf8")

def world(data):
    geo.LEVEL, geo.OUT, geo.CACHE = LEVEL, OUT, CACHE / "mesh"
    for folder in (geo.CACHE, OUT/"textures",OUT/"meshes"):
        folder.mkdir(exist_ok=True,parents=True)
    geo.SOURCE = {p.name.lower():p for parent in (ROOT/"Common",LEVEL) for p in parent.rglob("*")
                  if p.suffix.lower() in (".rgeom",".tree",".xbmp")}
    objects=[];walls=[];palette={};missing=set();seen=set()
    for layer, sections in data.items():
        if layer in ("FAKE_HOBBITS","PLOTS","PLOTS2","PESHERA"):continue
        for i,section in enumerate(sections):
            kind=section["name"]
            for r in section["rows"]:
                guid=r.get("GUID:s","")
                if kind=="Wall" and r.get("ApplyToBilbo:d"):
                    walls.append(dict(guid=guid,layer=layer,name=r["Name:s"],p=r['Pos:fff'],r=r['Rot:fff'],half=r['Size:fff']))
                if kind not in KINDS or guid in seen:continue
                key=Path(r.get("HighLOD:s",r.get("Resource:s",r.get("GeometryResource:s","")))).name.lower()
                if key not in geo.SOURCE:
                    if key:missing.add(key)
                    continue
                seen.add(guid)
                colliding=not r.get('DoesNotCollide:d') and kind not in ("Pickup","Skybox","TreeLeafCluster")
                if layer=="OH_SKYBOX":colliding=False
                row=dict(guid=guid,layer=layer,asset=key,kind=kind,name=r.get('ObjName:s',r.get('Name:s','')),
                         p=r.get("Pos:fff",r.get("InitialPos:fff",[0.,0.,0.])),r=r.get("Orient:fff",r.get("Orientation:fff",[0.,0.,0.])),s=r.get("Scale:fff",[1.,1.,1.]),
                         active=not bool(r.get("IsHidden:d")),collision=colliding)
                if kind=="Pickup":row.update(spin=bool(r.get("RotatesSlowly:d")),bob=bool(r.get("BobsSlowly:d")))
                if key not in palette and i+1<len(sections) and sections[i+1]["name"]=="VertColors":
                    palette[key]=[v["Color:dddd"] for v in sections[i+1]["rows"]]
                objects.append(row)
    shared={}
    for dest in ("ch01_world/world.json","campaign/ch02_data/world.json"):
        old=json.loads((ROOT/"GodotPrototype"/dest).read_text(encoding="utf8"))["assets"]
        for key,row in old.items():
            if key.startswith(("inst_couragepoint_","inst_silverpenny","coinbag","coinpickup","savepedestal","stonepile","health_potion","antidote_potion")):
                shared[key]={"path":row["path"]}
    refs=set();assets={}
    keys=sorted({o["asset"] for o in objects})
    def convert(k):
        if k in shared:return None
        return geo.write_glb(geo.SOURCE[k],palette.get(k,[]))
    with ThreadPoolExecutor(6) as workers:
        for k,v in zip(keys,workers.map(convert,keys)):
            if k in shared:assets[k]=shared[k]
            elif v:
                assets[k]={"path":RES+"meshes/"+geo.slug(Path(k).stem)+".glb"};refs.update(n for n in v[2] if n in geo.SOURCE)
        list(workers.map(geo.texture_png,sorted(refs)))
    objects=[o for o in objects if o["asset"] in assets]
    write("world.json",dict(assets=assets,objects=objects,walls=walls,motion={},water=[]))
    print(len(objects),"placements",len(assets),"meshes",len(refs),"textures",len(walls),"walls; missing",sorted(missing),flush=True)

if __name__=="__main__":world(tables())
