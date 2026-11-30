"""Bake PC CH00 hand-anchored melee events in metres for authoritative collision."""
import json
import shlex
import struct
from collections import defaultdict

from ch00_export import ROOT, DEST, layers
from ch01_actors_export import SCALE, clean_name, read_clip, sections

CLIPS = {'GOBLIN':['s_left','s_right','s_double','s_jump'],
         'WARMANELF':['Attack'], 'WARDWARF':['Attack']}

def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])

def rotate(q,p):
    u=cross(q,p)
    v=cross(q,u)
    return tuple(p[i]+2*(q[3]*u[i]+v[i]) for i in range(3))

def rounded(vector):
    return [round(float(x),6) for x in vector]

def bake_clip(source,name):
    group=sections(source)
    idx=next(i for i,row in enumerate(group['parsed']['anims']) if clean_name(row[0])==name)
    head=bytes(group['raw']['anims'][idx])
    count,first=struct.unpack_from('<2H',head,38)
    _,frames,rotations,translations=read_clip(source,name)
    root=translations[0]
    bind=struct.unpack_from('<3f',bytes(group['raw']['joints'][0]),40)
    windows=defaultdict(list)
    reach=0.
    for slot in range(first,first+count):
        event=bytes(group['raw']['audios'][slot])
        if event[4:36].partition(b'\0')[0]!=b'Pain':continue
        start,end,hand=struct.unpack_from('<3i',event,72)
        radius=struct.unpack_from('<f',event,92)[0]*SCALE
        authored=struct.unpack_from('<3f',event,124)
        inverse_bind=struct.unpack_from('<16f',bytes(group['raw']['joints'][hand]),64)
        local=[(sum(inverse_bind[c*4+r]*authored[c] for c in range(3))+inverse_bind[12+r])*SCALE for r in range(3)]
        points=[]
        for frame in range(start,end+1):
            p=local
            bone=hand
            while bone!=65535:
                p=rotate(rotations[bone][frame],p)
                t=translations[bone][frame]
                # Runtime moves the actor across the floor. Preserve the native
                # vertical pelvis motion; the horizontal root is accounted for separately.
                translation=[t[i]*100*SCALE if bone!=0 or i==1 else bind[i]*SCALE for i in range(3)]
                p=[p[i]+translation[i] for i in range(3)]
                bone=group['parsed']['joints'][bone][1]
            reach=max(reach,-p[2]-(root[frame][2]-root[0][2])*100*SCALE+radius)
            points.append(rounded(p))
        windows[start,end].append({'r':round(radius,6),'points':points})
    return {'fps':head[47], 'frames':frames, 'reach':round(reach,5),
            'root':[rounded(((frame[0]-root[0][0])*100*SCALE,0,(frame[2]-root[0][2])*100*SCALE)) for frame in root],
            'windows':[{'first':a,'last':b,'spheres':s} for (a,b),s in sorted(windows.items())]}

def bake():
    clips={group:{name:bake_clip(ROOT/'Common/CHARACTERS'/(group+'ANIMS.CHARANIM'),name) for name in names} for group,names in CLIPS.items()}
    damage={}
    for ln in (ROOT/'Common/AI/PAINTABLE.INFO').read_text('cp1252').splitlines():
        if not ln.startswith('"'):continue
        cols=shlex.split(ln)
        if cols[0].endswith('_Swing'):
            damage[cols[0][:-6].replace('_',' ').lower()]=[int(cols[1]),int(cols[2])]
    ai=ROOT/'Common/AI'
    jump_types={}
    block_types={}
    for ln in (ai/'CREATURELIST.INFO').read_text('cp1252').splitlines():
        if not ln.startswith('"'):continue
        row=shlex.split(ln)
        definition=ai/(row[2].upper()+'ANIMS.INFO')
        if definition.exists():
            entries=(shlex.split(line) for line in definition.read_text('cp1252').splitlines() if line.startswith('"'))
            kinds={entry[1] for entry in entries if len(entry)>1}
            jump_types[row[0]]='JUMP_ATTACK' in kinds
            block_types[row[0]]='BLOCK' in kinds
    actors={}
    for layer,sections_ in layers().items():
        if not layer.startswith('CH00_NPC_'):continue
        for i,entry in enumerate(sections_):
            if entry['name']!='NPC':continue
            npc=entry['rows'][0]
            state=sections_[i+2]['rows'][0]
            vals=damage[npc['CreatureType:s'].lower()]
            cfg={'team':npc['Team:d'],'invulnerable':bool(npc['Invulnerable:d']),'damage_bilbo':vals[0],'damage_npc':vals[1],'attack_radius':state['AttackRadius:f']*SCALE,'attack_delay':state['AttackDelay:f']}
            if block_types.get(npc['CreatureType:s']):
                shield=npc['ShieldProp:s'].upper()!='NONE'
                cfg.update(guard='shield_block' if shield else 'block', block_percent=state['BlockPercent:d'],
                           guard_factor=state['ShieldBlockDamageModifier:f' if shield else 'BlockDamageModifier:f'])
            if jump_types.get(npc['CreatureType:s']):
                cfg.update(jump_min=state['MinJumpAttackRadius:f']*SCALE,jump_max=state['JumpAttackRadius:f']*SCALE,
                           jump_percent=state['DoJumpAttack:d'])
            actors[npc['GUID:s']]=cfg
    out=DEST/'melee.json'
    out.write_text(json.dumps({'clips':clips,'actors':actors},separators=(',',':')),'utf8')
    print(out,len(actors),'placements',[(g,c,d['reach']) for g,m in clips.items() for c,d in m.items()])

if __name__=='__main__':bake()

