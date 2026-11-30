"""Bake Bilbo's native in-place gait cycles and equip the large source Sting prop."""
import json
import math
from pathlib import Path

import ch01_actors_export as rigs
import ch01_actors_props as props

LIBRARY = rigs.COMMON / 'BILBO/BILBOPCANIMS.CHARANIM'
BASE = rigs.LEVEL / 'BILBO.ANIM'
GROUND = {'walk_no_weapon','walk_weapon','run_no_weapon','run_weapon','idle_no_weapon','idle_weapon',
          'sneak_no_weapon','sneak_weapon','idle_sneak','pole_ready','carry_walk','carry_idle',
          'push_block_forward','trudge_water_no_weapon','trudge_water_weapon'}
CLIMB = {'edge_left','edge_right','climb_left_cliff','climb_right_cliff','climb_cliff','climb_down_cliff',
         'climb_up_ladder','climb_down_ladder','rope_climb_up','rope_climb_down'}


def relative_root(name, keys, bind):
    """Remove displacement that physics supplies, preserving sway, hip height and step bounce."""
    origin, end = keys[0], keys[-1]
    frames = len(keys)
    def sample(index, v):
        t=index / max(1,frames-1)
        v=[x*100*rigs.SCALE for x in v]
        out=[v[axis]-(origin[axis]+(end[axis]-origin[axis])*t)*100*rigs.SCALE+bind[axis] for axis in range(3)]
        if name in GROUND or name=='pole_ready_stand':
            out[1]=v[1]
        return out
    return [sample(i,v) for i,v in enumerate(keys)]


def main():
    clips={}
    for path in (LIBRARY,BASE):
        for record in rigs.sections(path)['parsed']['anims']:
            name=rigs.clean_name(record[0])
            if name:clips.setdefault(name.casefold(),(path,name))
    assert len(clips)>=140
    rigs.export_model(rigs.COMMON/'BILBO/BILBO.NPCGEOM',BASE, set(clips.values()))
    speeds={}
    for name in sorted(GROUND|CLIMB):
        _,n,_,translations=rigs.read_clip(LIBRARY,name)
        delta=[(b-a)*100*rigs.SCALE for a,b in zip(translations[0][0],translations[0][-1])]
        speed=math.sqrt(sum(x*x for x in delta))/((n-1)/30)
        if speed>0.1:speeds[name]=round(speed,5)
    (rigs.DEST/'bilbo_gaits.json').write_text(json.dumps(speeds,indent=2),encoding='utf8')
    props.mesh(rigs.COMMON/'PROPS/sting_prop.rgeom','equipped_sting')
    print('Bilbo',len(clips),'clips; native speeds',speeds)
if __name__=='__main__':main()

