"""Shape the two converted terrain chunks sharing the bank beside the mill wheel."""
import json
import math

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t*t*(3.0-2.0*t)

def offset(x, y, z):
    # Keep the bottom of the sluice, the foundations, and the surviving soft
    # banks at each end fixed. Move the upper edge inland and bevel the bed.
    along = smooth(-55.5, -46.0, x) * (1.0 - smooth(-32.0, -25.5, x))
    across = 1.0 - smooth(0.65, 2.9, abs(z + 125.07))
    depth = smooth(-36.45, -34.13, y)
    crest = 1.48 + .45*math.sin((x+42)*.39)
    return along * across * (-1.25*(1-depth) + crest*depth) * smooth(-38.18,-36.6,y)

def reshape(points, normals):
    new_points=[]
    new_normals=[]
    for (x,y,z),(nx,ny,nz) in zip(points,normals):
        dz=offset(x,y,z)
        new_points.append([x,y,z+dz])
        if abs(dz)<1e-7:
            new_normals.append([nx,ny,nz])
            continue
        e=.015
        dx=(offset(x+e,y,z)-offset(x-e,y,z))/(2*e)
        dy=(offset(x,y+e,z)-offset(x,y-e,z))/(2*e)
        ds=(offset(x,y,z+e)-offset(x,y,z-e))/(2*e)
        new_z=nz/max(.1,1+ds)
        n=[nx-dx*new_z,ny-dy*new_z,new_z]
        l=math.sqrt(sum(c*c for c in n))
        new_normals.append([c/l for c in n] if l else n)
    return new_points,new_normals


def bake_waterline(positions, groups, path):
    """Keep the drawn triangles overlapping the three local pressure volumes."""
    triangles = []
    for material, indices in groups.items():
        if "waterchurned" not in material.lower():
            continue
        for i in range(0, len(indices), 3):
            triangle = [positions[j] for j in indices[i:i + 3]]
            x, _, z = zip(*triangle)
            if min(x) > -24 or max(x) < -49.1 or min(z) > -124 or max(z) < -133.1:
                continue
            triangles.append([[round(c, 4) for c in v] for v in triangle])
    path.write_text(json.dumps(triangles, separators=(",", ":")), encoding="utf8")
