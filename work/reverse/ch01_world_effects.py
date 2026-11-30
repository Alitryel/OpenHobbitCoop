"""Build looping glTF scenes for CH01 rigid parts with independently animated pivots."""
from pathlib import Path

from ch01_actors_export import Scene
from extract_ch01_skeleton_tracks import extract_clip


def bake_effect(key, source, cache, destination, scale, slug, clips=None):
    obj = cache / (source.stem + '.obj')
    materials = {}
    for line in obj.with_suffix('.mtl').read_text().splitlines():
        kind, _, value = line.partition(' ')
        if kind == 'newmtl': name = value
        if kind == 'map_Kd': materials[name] = slug(Path(value).stem)
    xyz, normals, uv, pieces = [], [], [], {}
    for line in obj.read_text().splitlines():
        kind, _, value = line.partition(' ')
        if kind == 'v': xyz.append([float(v)*scale for v in value.split()])
        if kind == 'vn': normals.append(list(map(float,value.split())))
        if kind == 'vt': uv.append(list(map(float,value.split()[:2])))
        if kind == 'g':
            piece = {'name':value, 'faces':[]}
            pieces[value.lower()] = piece
        if kind == 'usemtl': piece['texture'] = materials[value]
        if kind == 'f': piece['faces'].extend(int(v.split('/')[0])-1 for v in value.split())
    names = clips or ['']
    decoded = [extract_clip(source.with_suffix('.ANIM'),name) for name in names]
    native = decoded[0]
    s = Scene()
    if clips:
        del s.doc['skins']
    # Ambient flocks use one rigidly weighted skin. Each wing and leaf retains
    # its native pivot and animation, sharing a draw surface with its material.
    groups = {}
    joints, inverse_binds = [], []
    scene_name = source.stem.lower()
    s.doc['scenes'] = [{'nodes':[0]}]
    s.doc['nodes'] = [{'name':scene_name,'children':[]}]
    textures={}
    timelines = []
    for clip in decoded:
        motion = {'name':slug(clip['name']) if clips else 'ambient_loop','samplers':[],'channels':[]}
        times = s.acc([(i/30,) for i in range(clip['frames'])], 'SCALAR','f',True)
        s.doc['animations'].append(motion)
        timelines.append((motion,times))
    absolute_pivots = []
    node_ids = {}
    for track_id,track in enumerate(native['tracks']):
        parent=track['parent']
        pivot=[n*scale*100 for n in track['bind_translation']]
        abs_pivot=[v+absolute_pivots[parent][k] for k,v in enumerate(pivot)] if parent>=0 else pivot
        absolute_pivots.append(abs_pivot)
        part = pieces.get(track['name'].lower())
        if not part: continue
        tex = part['texture']
        if tex not in textures:
            textures[tex] = len(s.doc['textures'])
            i = textures[tex]
            s.doc['images'].append({'uri':'../textures/'+tex+'.png'})
            s.doc['textures'].append({'source':i})
            s.doc['materials'].append({'name':tex,'doubleSided':True,'alphaMode':'MASK','alphaCutoff':0.25,
                'pbrMetallicRoughness':{'baseColorTexture':{'index':i},'metallicFactor':0,'roughnessFactor':1}})
        # Each original part is a rigid quad. Its first translation identifies the pivot
        # in source space; vertices and translation streams use 1:100 source units.
        used = list(dict.fromkeys(part['faces']))
        ix = {value:n for n,value in enumerate(used)}
        node = len(s.doc['nodes'])
        piece_node = {'name':part['name'], 'translation':pivot}
        if clips:
            attrs = {'POSITION':s.acc([[xyz[i][k]-abs_pivot[k] for k in range(3)] for i in used], 'VEC3','f',True),
                     'NORMAL':s.acc([normals[i] for i in used], 'VEC3','f'),'TEXCOORD_0':s.acc([uv[i] for i in used],'VEC2','f')}
            primitive = {'attributes':attrs, 'indices':s.acc([(ix[i],) for i in part['faces']],'SCALAR','u'), 'material':textures[tex]}
            piece_node['mesh'] = len(s.doc['meshes'])
            s.doc['meshes'].append({'name':part['name'],'primitives':[primitive]})
        else:
            group = groups.setdefault(tex, {'positions':[], 'normals':[], 'uv':[], 'bones':[], 'indices':[]})
            offset = len(group['positions'])
            group['indices'].extend((offset + ix[i],) for i in part['faces'])
            group['positions'].extend(xyz[i] for i in used)
            group['normals'].extend(normals[i] for i in used)
            group['uv'].extend(uv[i] for i in used)
            group['bones'].extend([(len(joints),0,0,0)] * len(used))
            joints.append(node)
            x,y,z = abs_pivot
            inverse_binds.append((1,0,0,0, 0,1,0,0, 0,0,1,0, -x,-y,-z,1))
        s.doc['nodes'].append(piece_node)
        parent_node=node_ids.get(parent,0)
        node_ids[track_id]=node
        s.doc['nodes'][parent_node].setdefault('children',[]).append(node)
        for clip,(motion,times) in zip(decoded,timelines):
            data=clip['tracks'][track_id]
            for path,values,kind in [('rotation',data['rotations'],'VEC4'),
                     ('translation',[[n*scale*100 for n in vec] for vec in data['translations']],'VEC3')]:
                ix=len(motion['samplers'])
                motion['samplers'].append({'input':times,'output':s.acc(values,kind,'f'),'interpolation':'LINEAR'})
                motion['channels'].append({'sampler':ix,'target':{'node':node,'path':path}})
    if groups:
        primitives = []
        for tex, group in groups.items():
            attrs = {'POSITION':s.acc(group['positions'],'VEC3','f',True),
                     'NORMAL':s.acc(group['normals'],'VEC3','f'), 'TEXCOORD_0':s.acc(group['uv'],'VEC2','f'),
                     'JOINTS_0':s.acc(group['bones'],'VEC4','u'),
                     'WEIGHTS_0':s.acc([(1.,0.,0.,0.)] * len(group['bones']),'VEC4','f')}
            primitives.append({'material':textures[tex], 'attributes':attrs, 'indices':s.acc(group['indices'],'SCALAR','u')})
        s.doc['meshes'].append({'name':scene_name + '_flock', 'primitives':primitives})
        s.doc['skins'].append({'joints':joints, 'inverseBindMatrices':s.acc(inverse_binds,'MAT4','f')})
        s.doc['nodes'][0]['children'].append(len(s.doc['nodes']))
        s.doc['nodes'].append({'name':'Flock', 'skin':0, 'mesh':0})
    destination.mkdir(exist_ok=True)
    s.save(destination/(scene_name+'.glb'))
    return 'res://ch01_world/effects/'+scene_name+'.glb'
