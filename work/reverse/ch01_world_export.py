"""Bake the installed PC CH01 exports into indexed, textured glTF meshes for Godot.

Uses HMCT's three offline converters on copies. All distances use the same
0.017 scale as Bag End. Only model inputs and generated files are touched.
"""
import json
import math
import re
import shutil
import struct
import sys
import subprocess
from array import array
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
LEVEL = ROOT / "Levels/CH01_HOBBITON"
TOOLS = ROOT / "work/HMCT/tools"
CACHE = ROOT / "work/ch01_world"
OUT = ROOT / "GodotPrototype/ch01_world"
SCALE = 0.017
ZERO = [0, 0, 0]
KINDS = {"PlaySurface", "RigidInstance", "TreeLeafCluster", "Pickup", "Switch", "PushBox", "TreasureChest", "SavePedestal", "Skybox"}
# PC pickup models have an outward textured solid and a slightly enlarged
# inward-facing silhouette. Its UVs cover a black swatch (including when both
# shells use the same native material). Never draw their back faces.
INK_PICKUPS = {
    "inst_htown_apple", "stonepile", "throwingstone", "health", "health_potion",
    "nails", "hammer", "sugar", "spice", "needlepickup", "sackwheat", "egg",
    "berries", "teacakes", "flour", "sausagepu", "vigor", "coinpickup05",
}
SOURCE = {}
for folder in [ROOT / "Common", LEVEL]:
    SOURCE.update({p.name.lower(): p for p in folder.rglob("*") if p.is_file() and p.suffix.lower() in (".rgeom", ".xbmp", ".tree")})


def slug(name):
    return re.sub(r"[^a-z0-9_-]+", "_", name.lower()).strip("_")


def convert(tool, args, directory):
    result = subprocess.run([TOOLS / tool, *args], cwd=directory, capture_output=True)
    if result.returncode:
        raise RuntimeError(f"{tool}: {args}: {result.returncode}")


def decode_layer(path):
    target = CACHE / "layers" / path.name
    if path.stat().st_size == 0:
        return []
    shutil.copyfile(path, target)
    convert("exporttool.exe", ["-json", "-d", target.name], target.parent)
    return json.loads(Path(str(target) + ".json").read_bytes().decode("cp1252", errors="replace"))


def read_obj(asset, keep_material_names=False, group_name=None):
    obj = CACHE / (asset.stem + ".obj")
    convert("rgeom2obj.exe", [str(asset), obj.name], CACHE)
    materials = {}
    for line in obj.with_suffix(".mtl").read_text("cp1252", errors="replace").splitlines():
        kind, _, value = line.partition(" ")
        if kind == "newmtl":
            name = value
            materials[name] = ""
        if kind == "map_Kd":
            materials[name] = Path(value.strip()).name.lower()
    terrain = bool(re.fullmatch(r"htown01_ps[0-9]*", asset.stem, re.I))
    positions, normals, uvs = [], [], []
    groups = defaultdict(list)
    group = None
    for line in obj.read_text("cp1252", errors="replace").splitlines():
        kind, _, value = line.partition(" ")
        if kind == "v":
            positions.append([float(c) * SCALE for c in value.split()])
        elif kind == "vn":
            normals.append(list(map(float, value.split())))
        elif kind == "vt":
            u,v = map(float, value.split()[:2])
            uvs.append([u, v])
        elif kind == "g":
            group = value.strip()
        elif kind == "usemtl":
            name = value
        elif kind == "f" and (group_name is None or group == group_name):
            indices = [int(ref.partition("/")[0])-1 for ref in value.split()]
            if len(indices) != 3:
                raise ValueError(f"non-triangle in {obj}")
            key = materials.get(name, "")
            if terrain or keep_material_names:
                key += "|" + name
            groups[key].extend(indices)
    if group_name:
        used = sorted({i for indices in groups.values() for i in indices})
        compact = {old: new for new, old in enumerate(used)}
        return ([positions[i] for i in used], [normals[i] for i in used], [uvs[i] for i in used],
                {k: [compact[i] for i in indices] for k, indices in groups.items()})
    return positions, normals, uvs, groups


def read_tree(asset):
    data = asset.read_bytes()
    version, count = struct.unpack_from("<II", data)
    if version != 1002 or struct.unpack_from("<I", data, 152 + 12 * count)[0] != version:
        raise ValueError(f"Unrecognized TREE {asset}")
    corners = list(struct.iter_unpack("<3f",data[12:60]))
    offsets = list(struct.iter_unpack("<3f",data[152:152 + count*12]))
    image = re.search(rb"([\w .\[\]-]+\.xbmp)\x00", data, re.I).group(1).decode().lower()
    positions, normals, uvs, indices = [], [], [], []
    for n,(x,y,z) in enumerate(offsets):
        # Billboard cards use the game's quad extents and local cluster offsets.
        # Stagger their azimuth to preserve canopy density in a static 3D scene.
        angle = n * 2.399963
        c,s = math.cos(angle), math.sin(angle)
        first = len(positions)
        for (dx,dy,_),uv in zip(corners,[(0,0),(1,0),(1,1),(0,1)]):
            positions.append([(x+dx*c)*SCALE,(y+dy)*SCALE,(z+dx*s)*SCALE])
            normals.append([-s,0,c])
            uvs.append(uv)
        indices.extend(first+i for i in (0,1,2,0,2,3))
    return positions,normals,uvs,{image:indices}


def terrain_uv(asset, positions, uvs):
    # Match the visible vertices emitted by HMCT to 40/48-byte PC vertices.
    # A material can have an independent world-space mask UV after its tiled UV.
    raw = asset.read_bytes()
    result = []
    for p,uv in zip(positions,uvs):
        x,y,z = (v / SCALE for v in p)
        candidates = raw.find(struct.pack("<f",x))
        while candidates != -1:
            if candidates + 40 <= len(raw):
                row = struct.unpack_from("<10f",raw,candidates)
                if (abs(row[1]-y)<0.0001 and abs(row[2]-z)<0.0001
                    and abs(row[6]-uv[0])<0.00001 and abs(row[7]-uv[1])<0.00001):
                    result.append([row[8],row[9]])
                    break
            candidates = raw.find(struct.pack("<f", x), candidates+1)
        else:
            # Terrain chunks share the same projected mask. Calibrated against
            # the raw UV pairs in PS and PS01; handles OBJ decimal rounding.
            result.append([0.44461-x*0.000051168,0.27430-z*0.00006182])
    return result


def write_glb(asset, colors, blend=None, *, destination=None, image_directory="../textures", center=False, group_name=None):
    if asset.stem.lower() == "htown01_water01":
        from ch02_terrain_export import NativeBlend
        blend = NativeBlend(asset)  # preserve the independent opacity UV and native slot names
    positions,normals,uvs,groups = read_tree(asset) if asset.suffix.lower()==".tree" else read_obj(asset, blend is not None, group_name)
    native_positions = positions
    if asset.stem.lower() in {"htown01_ps17", "htown01_ps19"}:
        from ch01_mill_bank import reshape
        positions, normals = reshape(positions, normals)
    if asset.stem.lower() == "htown01_water04":
        from ch01_mill_bank import bake_waterline
        bake_waterline(positions, groups, OUT / "millrace_surface.json")
    groups={k:v for k,v in groups.items() if v}
    if not positions or not groups:
        return None
    if center:
        origin = [(min(axis) + max(axis)) * 0.5 for axis in zip(*positions)]
        positions = [[value - offset for value, offset in zip(point, origin)] for point in positions]
    doc = {"asset":{"version":"2.0","generator":"CH01 HMCT world importer"},"scene":0,"scenes":[{"nodes":[0]}],
           "nodes":[{"name":slug(asset.stem),"mesh":0}],"meshes":[{"primitives":[]}],"materials":[],"textures":[],
           "images":[],"buffers":[{}],"bufferViews":[],"accessors":[]}
    binary=bytearray()
    def accessor(rows, ty, component, shape, target, **extras):
        flat = array(ty, rows) if shape=="SCALAR" else array(ty,(v for row in rows for v in row))
        binary.extend(bytes(-len(binary)%4))
        offset=len(binary)
        binary.extend(flat.tobytes())
        view=len(doc["bufferViews"])
        doc["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(binary)-offset,"target":target})
        doc["accessors"].append({"bufferView":view,"componentType":component,"count":len(rows),"type":shape,**extras})
        return len(doc["accessors"])-1
    attributes={"POSITION":accessor(positions,"f",5126,"VEC3",34962,min=list(map(min,zip(*positions))),max=list(map(max,zip(*positions))))}
    if len(normals)==len(positions):
        attributes["NORMAL"]=accessor(normals,"f",5126,"VEC3",34962)
    if len(uvs)==len(positions):
        attributes["TEXCOORD_0"]=accessor(uvs,"f",5126,"VEC2",34962)
    if asset.suffix.lower()==".tree":
        corners=list(struct.iter_unpack("<3f",asset.read_bytes()[12:60]))
        attributes["TEXCOORD_1"]=accessor([[corners[i%4][0]*SCALE,corners[i%4][1]*SCALE] for i in range(len(positions))],"f",5126,"VEC2",34962)
    if len(colors)==len(positions):
        attributes["COLOR_0"]=accessor(colors if blend else [[*c[:3],255] for c in colors],"B",5121,"VEC4",34962,normalized=True)
    is_pickup=bool(re.fullmatch(r"inst_(couragepoint_(1|5|10|20|50)|silverpenny)",asset.stem,re.I))
    is_coinbag = asset.stem.lower() == "coinbag"
    native_ink = asset.stem.lower() in INK_PICKUPS - {"inst_htown_apple","stonepile","throwingstone"}
    if is_pickup or is_coinbag or native_ink:
        from ch01_pickup_material import pickup_surfaces
        groups=pickup_surfaces(groups,positions,uvs)
    is_terrain=bool(re.fullmatch(r"htown01_ps[0-9]*",asset.stem,re.I))
    if blend:
        attributes["TEXCOORD_1"]=accessor(blend.second_uvs(positions,uvs),"f",5126,"VEC2",34962)
    if blend and blend.instanced:
        # Godot imports TEXCOORD_2 into CUSTOM0.xy. Preserve the original index
        # across GLTF vertex deduplication for the placed rock's baked-light row.
        attributes["TEXCOORD_2"]=accessor([(i,0) for i in range(len(positions))],"f",5126,"VEC2",34962)
    from ch01_cliff_materials import CLIFFS
    if asset.stem.lower() in CLIFFS:
        # Preserve pre-deduplication indices into the native per-instance VertColors table.
        attributes["TEXCOORD_1"] = accessor([(i,0) for i in range(len(positions))], "f", 5126, "VEC2", 34962)
    from ch01_tree_materials import TRUNKS, channels
    if asset.stem.lower() in TRUNKS:
        tree_shadow, tree_grass = channels(asset, CACHE, positions)
        attributes["TEXCOORD_1"] = accessor(tree_shadow, "f", 5126, "VEC2", 34962)
        attributes["TEXCOORD_2"] = accessor(tree_grass, "f", 5126, "VEC2", 34962)
    if is_terrain:
        attributes["TEXCOORD_1"]=accessor(terrain_uv(asset, native_positions, uvs),"f",5126,"VEC2",34962)
    terrain=[]; textures=[]
    for material_key,idx in groups.items():
        texture,_,material_name=material_key.partition("|")
        textures.append(texture)
        if is_terrain:
            second=material_name.lower().split("/")[-1]
            second={"sand":"lvl_htown_sand[d].xbmp","rock":"lvl_htown_rockwallb_mip0[d].xbmp","soil":"lvl_htown_soil[d].xbmp"}[second]
            terrain.append([slug(Path(texture).stem),slug(Path(second).stem)])
            textures.extend([second,"lvl_htown_blend_mip0[m].xbmp"])
        mat={"name":texture or "Base","doubleSided":True,"pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":1}}
        # These PC meshes contain an enlarged, inward-facing ink silhouette.
        # Rendering its back faces in front of the textured fruit or rocks
        # covers those surfaces with the black swatch on the native atlas.
        if asset.stem.lower() in INK_PICKUPS:
            mat["doubleSided"] = False
        if native_ink:
            mat["name"] = slug(asset.stem) + "_" + material_name
            # The [D] texture holds real coverage in this swatch: often zero,
            # sometimes translucent (berries, egg, vigor). Its face with the
            # full atlas is opaque; the same alpha on that face controls gloss.
            if material_name == "shell":
                mat["alphaMode"] = "BLEND"
        if blend:
            mat["name"] = material_name
            if material_name in blend.layers:
                textures.extend(blend.layers[material_name])
        if texture and texture in SOURCE:
            image_id=len(doc["images"])
            doc["images"].append({"uri":image_directory+"/"+slug(Path(texture).stem)+".png"})
            doc["textures"].append({"source":image_id})
            mat["pbrMetallicRoughness"]["baseColorTexture"]={"index":image_id}
            if "[rgba]" in texture or "[m]" in texture:
                mat["alphaMode"]="MASK"
                mat["alphaCutoff"]=0.22
        if is_coinbag:
            # The black outer surfaces have inward-facing triangles. Double-sided
            # rendering turns the native silhouette into an opaque black sack.
            mat["name"] = slug(Path(texture).stem) + "_" + material_name
            mat["doubleSided"] = False
            if texture == "silvercoin[d].xbmp" and material_name == "shell":
                mat["alphaMode"] = "BLEND"
        if is_pickup:
            mat["name"] = asset.stem.lower() + "_" + material_name
            if material_name == "shell":
                mat["alphaMode"]="BLEND"
                mat["doubleSided"]=False
            else:
                mat["pbrMetallicRoughness"]["roughnessFactor"]=0.38
                mat["pbrMetallicRoughness"]["metallicFactor"]=0.35 if asset.stem.upper()=="INST_SILVERPENNY" else 0.12
        if "shads" in texture or "shadows" in asset.stem.lower():
            mat["alphaMode"]="BLEND"
            mat["pbrMetallicRoughness"]["baseColorFactor"]=[1,1,1,0.33]
        if asset.stem.lower()=="htown-skybox":
            mat["extensions"]={"KHR_materials_unlit":{}}
            mat["alphaMode"]="BLEND" if "[rgba]" in texture else "OPAQUE"
            doc["extensionsUsed"]=["KHR_materials_unlit"]
        if re.search(r"water[0-9]*$", asset.stem,re.I):
            mat["alphaMode"]="BLEND"
            mat["pbrMetallicRoughness"]["baseColorFactor"]=[0.45,0.70,0.77,0.52]
        mat_id=len(doc["materials"]);doc["materials"].append(mat)
        doc["meshes"][0]["primitives"].append({"attributes":attributes,"indices":accessor(idx,"I",5125,"SCALAR",34963),"material":mat_id})
    if not doc["images"]:
        del doc["images"],doc["textures"]
    binary.extend(bytes(-len(binary)%4))
    doc["buffers"][0]["byteLength"]=len(binary)
    body=json.dumps(doc,separators=(",",":")).encode()
    body+=b" "*(-len(body)%4)
    path=destination or OUT/'meshes'/(slug(asset.stem)+'.glb')
    payload = (struct.pack("<4sII",b"glTF",2,28+len(body)+len(binary))+struct.pack("<I4s",len(body),b"JSON")+body+struct.pack("<I4s",len(binary),b"BIN\x00")+binary)
    if not path.exists() or path.read_bytes()!=payload:
        path.write_bytes(payload)
    return len(positions),sum(len(v)//3 for v in groups.values()),textures,terrain


INK_TEXTURES = {
    "mushroom[d].xbmp", "sugar_s[d].xbmp", "spice[d].xbmp", "toolbox[d].xbmp",
    "needle_gloss[d].xbmp", "sackwheat[d].xbmp", "egg[d].xbmp", "berries[d].xbmp",
    "teacakes[d].xbmp", "flour_s[d].xbmp", "healthpotion[d].xbmp", "vigor[d].xbmp",
}


def texture_png(key, retain_alpha=False):
    dds=CACHE/(slug(Path(key).stem)+".dds")
    convert("xbmpconverter.exe",[str(SOURCE[key]),str(dds)],CACHE)
    with Image.open(dds) as image:
        from io import BytesIO
        buffer=BytesIO()
        image.convert("RGBA" if retain_alpha or key in INK_TEXTURES or "[rgba]" in key or "[m]" in key or key == "pickupstar01.xbmp" or key.startswith(("inst_couragepoint_","silvercoin[")) else "RGB").save(buffer,format="PNG")
        png=OUT/"textures"/(dds.stem+".png")
        payload=buffer.getvalue()
        if not png.exists() or png.read_bytes()!=payload:
            png.write_bytes(payload)
        settings=Path(str(png)+".import")
        if settings.exists():
            previous=settings.read_text()
            updated=previous.replace("mipmaps/generate=false","mipmaps/generate=true").replace("detect_3d/compress_to=1","detect_3d/compress_to=0")
            if updated!=previous:settings.write_text(updated)


def clutter_rows():
    data=(LEVEL/"CLUTTER.BIN").read_text("ascii")
    definitions, table=data.rsplit("[ clutter :",1)
    keys=re.findall(r'^\s+"([^"]+\.rgeom)"',definitions,re.M|re.I)
    for index,line in enumerate(l for l in table.splitlines() if re.match(r'^\s*\d+\s+-?\d+\.',l)):
        parts=line.split()
        key=keys[int(parts[0])].lower()
        yield {"guid":"CLUTTER_%03d"%index,"layer":"CLUTTER","name":Path(key).stem,"kind":"Clutter","asset":key,
               "p":list(map(float,parts[1:4])),"r":list(map(float,parts[4:7])),"s":[float(parts[7])]*3,"collision":False,"active":True}


def motion_tracks(keys, periodic=False):
    from extract_ch01_skeleton_tracks import extract_clip,clean_name,split_data_into_sections_and_parse
    tracks={}
    for key in sorted(keys):
        path=LEVEL/key.upper()
        if not path.is_file():continue
        group=split_data_into_sections_and_parse(path.read_bytes())["parsed"]["anims"]
        clip=extract_clip(path,clean_name(group[0][0]))
        root=clip["tracks"][0]
        if periodic:
            # Runtime interpolates adjacent keys and wraps at the final boundary.
            for channel in ("rotations","translations"):
                root[channel].append(root[channel][0])
        tracks[key]={"name":clip["name"],"pivot":root["bind_translation"],"rotations":root["rotations"],"translations":root["translations"]}
    return tracks


def main():
    for directory in (CACHE/"layers",OUT/"meshes",OUT/"textures"): directory.mkdir(parents=True,exist_ok=True)
    layer_paths=sorted(LEVEL.glob("*.EXPORT"))
    objects=[]; walls=[]; climb_faces=[]; water=[]; moving=set(); colors={}; sources=set(); missing=Counter(); unresolved=[]; skips=Counter()
    with ThreadPoolExecutor(8) as pool:
        for path, groups in zip(layer_paths,pool.map(decode_layer,layer_paths)):
            layer=path.stem.upper()
            for index,g in enumerate(groups):
                kind=g["name"]
                if kind=="Water":
                    for row in g.get("rows",[]):
                        if row["bDrown:d"]:
                            water.append({"guid":row["GUID:s"],"p":row["Pos:fff"],"r":row["Orient:fff"],"half":row["HalfDimensions:fff"]})
                if kind=="Wall":
                    for row in g.get("rows",[]):
                        if layer=="NAVWALLS" and row.get("CanClimb:d"):
                            climb_faces.append({"guid":row["GUID:s"],"name":row["Name:s"],"p":row["Pos:fff"],"r":row["Rot:fff"],
                                                "half":row["Size:fff"],"bilbo":bool(row.get("ApplyToBilbo:d"))})
                        if row.get("ApplyToBilbo:d"):
                            walls.append({"guid":row["GUID:s"],"layer":layer,"name":row["Name:s"],"p":row["Pos:fff"],"r":row["Rot:fff"],"half":row["Size:fff"]})
                if kind not in KINDS: continue
                for row in g.get("rows",[]):
                    key=Path(row.get("HighLOD:s",row.get("Resource:s",row.get("GeometryResource:s","")))).name.lower()
                    if not key:continue
                    if key not in SOURCE:
                        missing[key]+=1
                        unresolved.append({"guid":row["GUID:s"],"layer":layer,"asset":key,"kind":kind,
                                           "hidden":bool(row.get("IsHidden:d")),"bounds":row.get("BBox:ffffff",[])})
                        continue
                    sources.add(key)
                    # Per-vertex light data belongs to the immediately preceding instance.
                    if key not in colors and kind=="PlaySurface" and index+1<len(groups) and groups[index+1]["name"]=="VertColors":
                        colors[key]=[v["Color:dddd"] for v in groups[index+1]["rows"]]
                    pos=row.get("Pos:fff",row.get("InitialPos:fff",ZERO))
                    rot=row.get("Orient:fff",row.get("Orientation:fff",ZERO))
                    active=not bool(row.get("IsHidden:d")) and not layer.endswith("_LOW") and layer!="BRIDGE_FINAL"
                    if layer.startswith("BAGEND_INSTANCES") or layer=="BAGEND":
                        active=False # prototype owns interior in a separate space
                    collidable=(kind not in ("Pickup","TreeLeafCluster","Skybox") and not row.get("DoesNotCollide:d"))
                    objects.append({"guid":row["GUID:s"],"layer":layer,"name":row.get("Name:s",""),"kind":kind,"asset":key,"p":pos,"r":rot,"s":row.get("Scale:fff",[1,1,1]),"collision":bool(collidable),"active":active})
                    if kind=="TreeLeafCluster":
                        objects[-1]["leaves"]=[row.get("MaxRoll:f",0),row.get("TimeScale:f",0),row.get("NumPhases:d",1),
                                               row.get("FreezeStartDist:f",0),row.get("FreezeEndDist:f",0),row.get("MaxPitch:f",60),row.get("BaseRoll:f",0)]
                    if kind=="Pickup":
                        objects[-1]["spin"]=bool(row.get("RotatesSlowly:d"))
                        objects[-1]["bob"]=bool(row.get("BobsSlowly:d"))
                    motion=row.get("AnimationResource:s","").lower()
                    if row.get("IsMovingPlatform:d") or motion=="ch1_sandymansawing_saw.anim":
                        moving.add(motion);objects[-1].update(motion=motion,speed=row.get("AnimSpeed_:f",1),offset=row.get("AnimOffset_:f",0))
    for row in clutter_rows():
        if row["asset"] in SOURCE:
            sources.add(row["asset"])
            objects.append(row)
    assets={}; textures={"pickupstar01.xbmp"}
    # Parsing and packing is CPU-bound but converters can overlap.
    keys=sorted(sources)
    def bake(key):return write_glb(SOURCE[key], colors.get(key,[]))
    with ThreadPoolExecutor(5) as pool:
        for key, result in zip(keys,pool.map(bake,keys)):
            if result is None:
                skips[key]+=1;continue
            nv,nt,material,terrain=result
            assets[key]={"path":"res://ch01_world/meshes/"+slug(Path(key).stem)+".glb","vertices":nv,"triangles":nt}
            if terrain: assets[key]["terrain"]=terrain
            for tex in material:
                if tex in SOURCE:textures.add(tex)
                elif tex:missing[tex]+=1
        list(pool.map(texture_png,sorted(textures)))
    from ch01_world_effects import bake_effect
    for key in ("butterflies.rgeom","leaves_falling.rgeom","dragonflies.rgeom"):
        assets[key]["animated_scene"]=bake_effect(key,SOURCE[key],CACHE,OUT/"effects",SCALE,slug)
    key="lilypad_idleclosed.rgeom"
    assets[key]["lily_scene"]=bake_effect(key,SOURCE[key],CACHE,OUT/"effects",SCALE,slug,["idle_closed","impact","Impact Open","idle_open","closing"])
    lily_triggers={}
    for path in layer_paths:
        layer_file=CACHE/"layers"/(path.name+".json")
        if not layer_file.exists(): continue
        groups=json.loads(layer_file.read_bytes().decode("cp1252",errors="replace"))
        for i,group in enumerate(groups[:-1]):
            if group["name"]!="Trigger" or groups[i+1]["name"]!="TargetSetGuids":continue
            trigger=group["rows"][0]
            if str(trigger.get("ScriptResource:s","")).lower()!="lilypadscript.xsc":continue
            for target in groups[i+1]["rows"]:
                lily_triggers[target["Guid:g"]]={"p":trigger["Pos:fff"],"r":trigger["Orient:fff"],"half":trigger["HalfDimensions:fff"]}
    from ch01_cliff_materials import bake as bake_cliff_lighting
    from ch01_tree_materials import bake_masks
    bake_cliff_lighting(sys.modules[__name__], update_meshes=False)
    bake_masks(sys.modules[__name__])
    from ch01_water_surfaces import export_water_surfaces
    export_water_surfaces()
    from ch01_pickup_material import bake_reflections
    bake_reflections(sys.modules[__name__])
    plan={"lily_triggers":lily_triggers,"format":1,"scale":SCALE,"spawn":[-7.6,4,1430],"layers":[p.stem for p in layer_paths],"assets":assets,"objects":objects,"walls":walls,"climb_faces":climb_faces,"water":water,"motion":motion_tracks(moving | {"inst_htown_fencebrngt10deg_ani.anim"}),
          "texture_count":len(textures),"unresolved_objects":unresolved,"missing":dict(missing),"empty_meshes":dict(skips)}
    (OUT/"world.json").write_text(json.dumps(plan,ensure_ascii=False,separators=(",",":")),encoding="utf8")
    print("Baked",len(assets),"meshes",len(textures),"textures",len(objects),"instances",len(walls),"barriers","missing:",dict(missing),"empty",dict(skips))
if __name__=="__main__":main()
