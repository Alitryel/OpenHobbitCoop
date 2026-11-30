"""Export held props and their native per-animation attachment transforms."""
import json
import struct

from ch01_actors_export import (
    COMMON, LEVEL, DEST, SCALE, Scene, sections, clean_name, texture,
    decompress_animation, AnimationDecoder, skip_scale, decode_rotations,
)
from ch01_world_export import read_obj


def minus(a,b): return [x-y for x,y in zip(a,b)]

def mesh(source,name):
    pos,norm,uv,groups=read_obj(source)
    scene=Scene()
    attrs={'POSITION':scene.acc(pos,'VEC3','f',True),'NORMAL':scene.acc(norm,'VEC3','f'),'TEXCOORD_0':scene.acc(uv,'VEC2','f')}
    parts=[]
    for filename,indices in groups.items():
        idx=len(parts)
        scene.doc['images'].append({'bufferView':scene.view(texture(source.parent/filename)),'mimeType':'image/png'})
        scene.doc['textures'].append({'source':idx})
        scene.doc['materials'].append({'name':name,'pbrMetallicRoughness':{'baseColorTexture':{'index':idx},'roughnessFactor':.88,'metallicFactor':0}})
        parts.append({'attributes':attrs,'indices':scene.acc([(x,)for x in indices],'SCALAR','u'),'material':idx})
    scene.doc['meshes']=[{'primitives':parts}]
    scene.doc['nodes']=[{'name':name,'mesh':0}]
    scene.doc['scenes']=[{'nodes':[0]}]
    for key in ('skins','animations'):del scene.doc[key]
    scene.save(DEST/(name+'.glb'))

def stream(path,wanted,library):
    source=sections(path)
    for anim in source['parsed']['anims']:
        clip=clean_name(anim[0])
        frames,count,num_props,blocks,start,_=anim[-1]
        if not num_props: continue
        start_prop=struct.unpack_from('<H',anim[3],6)[0]
        props=source['parsed']['props'][start_prop:start_prop+num_props]
        matches=[(i,int.from_bytes(ref,'little')) for i,(name,ref) in enumerate(props) if clean_name(name).lower()==wanted.lower()]
        if not matches: continue
        idx,bone=matches[0]
        bone_name=clean_name(source['parsed']['joints'][bone][3]).strip()
        rest=[-v for v in struct.unpack_from('<3f',bytes(source['raw']['joints'][bone]),112)]
        values=[]
        for block in range(start,start+blocks):
            offset,size,_=source['parsed']['blocks'][block]
            raw=source['raw']['compressed_anim'][offset:]
            meta=decompress_animation(raw,size)
            out=AnimationDecoder().decode_animation(raw,size,source,strict=True)['output_buffer']
            n=meta['num_frames']
            el=count+idx
            ptr=struct.unpack_from('<I',out,el*4)[0]&0x03ffffff
            ptr=skip_scale(out,ptr,meta['scale_indices'][el],n)
            qs,ptr=decode_rotations(out,ptr,meta['rotation_indices'][el],n)
            mode=meta['translation_indices'][el]
            for f in range(n-1 if block<start+blocks-1 else n):
                p=list(struct.unpack_from('<3f',out,ptr+(f*12 if mode==3 else 0))) if mode else [0,0,0]
                q=qs[f]
                # Prop channels are in the model's bind space. This also applies
                # to the animated Bonestaff helper used in Gandalf's opening.
                p=minus(p,rest)
                values.append([round(x*SCALE,6) for x in p]+[round(x,6) for x in q])
        assert len(values)==frames,(clip,len(values),frames)
        if all(fr==values[0] for fr in values): values=values[:1]
        library[clip]={'bone':bone_name,'keys':values}

def main():
    mesh(COMMON/'BILBO/STAFF.RGEOM','equipped_staff')
    mesh(COMMON/'PROPS/GAND_STAFF.RGEOM','wizard_staff')
    mesh(COMMON/'PROPS/WEAPON_BALIN_ AXE.RGEOM','dwarf_axe')
    data={'bilbo':{},'gandalf':{},'dwarf':{}}
    stream(COMMON/'BILBO/BILBOPCANIMS.CHARANIM','Weapon',data['bilbo'])
    stream(COMMON/'CHARACTERS/GANDALFANIMS.CHARANIM','Shield',data['gandalf'])
    stream(LEVEL/'CHAR_GANDALF_BIND.ANIM','Shield',data['gandalf'])
    stream(COMMON/'CHARACTERS/DWARFANIMS.CHARANIM','Weapon',data['dwarf'])
    (DEST/'props.json').write_text(json.dumps(data,separators=(',',':')),encoding='utf8')
    print({k:len(v) for k,v in data.items()})

if __name__=='__main__': main()

