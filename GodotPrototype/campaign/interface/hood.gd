extends RefCounted

const BONE := "Bilbo_Bone_Head"
const MANTLE := "res://campaign/interface/satchel/mantle_bilbo.webp"
const DWARF_MANTLE := "res://campaign/interface/satchel/mantle_dwarf.webp"
const PROFILES := {
	"bilbo":[.282,.260,-.035,.405], "dwarf":[.320,.297,-.045,.389],
	"miller":[.245,.239,-.012,.386], "gardener":[.28,.274,.016,.410]}
# Continuous loops run from the opening around the face, over the crown, to
# the opening at the shoulders. Each row gives half-width, brow height/depth,
# and throat height/depth in Bilbo's head joint. No seam ends on the forehead.
const CUT := [
	[.204,.325,-.250,-.114,-.253], [.215,.343,-.248,-.125,-.258],
	[.241,.377,-.224,-.143,-.249], [.265,.407,-.156,-.155,-.227],
	[.280,.429,-.059,-.166,-.209], [.282,.428,.054,-.177,-.192],
	[.283,.393,.158,-.187,-.175], [.283,.312,.242,-.201,-.162],
	[.275,.186,.281,-.214,-.151], [.259,.045,.279,-.229,-.144],
	[.251,-.085,.260,-.239,-.138], [.235,-.206,.222,-.228,-.131],
	[.204,-.277,.166,-.190,-.118]]
const SECTIONS := 48
const CLOTH_THICKNESS := .011
static var cache := {}
static var hair_cache := {}
static var invisible:StandardMaterial3D

static func transparent()->StandardMaterial3D:
	if not invisible:
		invisible=StandardMaterial3D.new()
		invisible.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		invisible.albedo_color=Color(0,0,0,0)
	return invisible

static func _cut_point(t:float, angle:float, fit:Array, is_bilbo:bool) -> Vector3:
	var sample:=clampf(t,0.,1.)*(CUT.size()-1)
	var i:=mini(floori(sample),CUT.size()-2)
	var u:=sample-i
	var row:=PackedFloat32Array()
	for col in 5:
		var a:float=CUT[maxi(i-1,0)][col]
		var b:float=CUT[i][col]
		var c:float=CUT[i+1][col]
		var d:float=CUT[mini(i+2,CUT.size()-1)][col]
		row.append(cubic_interpolate(b,c,a,d,u))
	var side:=sin(angle);var up:=cos(angle)
	# A gently squared opening makes room for the cheeks without pointy tails.
	var face_y:=signf(up)*pow(absf(up),.84)
	var shoulder:=smoothstep(.65,1.,t)
	var y:=lerpf(row[3],row[1],.5+.5*face_y)
	var z:=lerpf(row[4],row[2],.5+.5*up)
	var width:=row[0]*(1.+.025*sin(3.*angle+.65)*sin(PI*t))
	var x:=side*width
	z+=side*side*(.018+.040*sin(PI*t))
	# Wool gathers at the base, then follows the source shoulder mantle.
	y-=side*side*.049*shoulder
	x-=.022*smoothstep(.55,.82,t)*(1.-shoulder)*maxf(0.,up)
	if is_bilbo:
		# The loose curls reach 0.496 m above the head joint. Give the crown
		# and temples room, then taper back to the existing shoulder opening.
		var above_collar:=smoothstep(-.14,.18,y)
		var face_edge:=1.-smoothstep(0.,.38,t)
		x*=1.+(.09+.09*face_edge)*above_collar
		# The face hem turns back behind the temples; a forward lip hides
		# the fringe when the native camera looks down over the brow.
		z+=.09*face_edge*smoothstep(-.13,.14,y)
		z+=.072*smoothstep(.01,.26,z)*smoothstep(-.18,.02,y)
		y+=.047*smoothstep(.00,.42,y)+.038*face_edge*smoothstep(.1,.32,y)
	return Vector3(x*fit[0]/.282,y*fit[3]/.405,z*fit[1]/.260+fit[2]+.035)

static func garment(role:="bilbo",rig:Skeleton3D=null)->ArrayMesh:
	var fit:Array=PROFILES.get(role,PROFILES.bilbo)
	var balin:=rig!=null and rig.find_bone("HeadBone")>=0
	if balin:fit=[.280,.273,-.022,.405]
	var head:="HeadBone" if balin else BONE
	var native:=rig.get_bone_global_rest(rig.find_bone(head)) if rig else Transform3D.IDENTITY
	var key:=[role,native,rig!=null,balin]
	if cache.has(key):return cache[key]
	var joints:=PackedInt32Array()
	if rig:
		var names:=[head,"NeckBone","ChestBone","CapeBone1"] if balin else [BONE,"Bilbo_Bone_Neck","Bilbo_Bone_Spine_Top","Bilbo_Bone_Cape_Top"]
		for name in names:
			joints.append(rig.find_bone(name))
	var vertex:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var colors:=PackedColorArray()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var faces:=PackedInt32Array()
	var is_bilbo:=role=="bilbo"
	var intervals:=(CUT.size()-1)*2
	# Last outer ring → rolled bottom hem → lining in reverse → rolled face hem.
	var loops:=2*(intervals+2)
	for ring in loops:
		var interior:=ring>intervals+1 and ring<loops-1
		var lip:=ring==intervals+1 or ring==loops-1
		var t:=float(ring)/intervals
		if interior:t=float(loops-2-ring)/intervals
		elif lip:t=0. if ring==loops-1 else 1.
		for index in SECTIONS:
			var angle:=TAU*index/SECTIONS
			var point:=_cut_point(t,angle,fit,is_bilbo)
			var across:=_cut_point(t,angle+.01,fit,is_bilbo)-_cut_point(t,angle-.01,fit,is_bilbo)
			var along:=(_cut_point(minf(1.,t+.002),angle,fit,is_bilbo)-_cut_point(maxf(0.,t-.002),angle,fit,is_bilbo)).normalized()
			var outer:=along.cross(across).normalized()
			var head_weight:=smoothstep(-.133,.082,point.y)
			var neck_weight:=(1.-head_weight)*smoothstep(-.235,-.06,point.y)
			var cape_weight:=(1.-head_weight-neck_weight)*smoothstep(-.07,.19,point.z)*.72
			var shoulder_weight:=maxf(0.,1.-head_weight-neck_weight-cape_weight)
			if interior:point-=outer*CLOTH_THICKNESS
			elif lip:point+=(along*(-1. if t==0. else 1.)-outer)*(CLOTH_THICKNESS*.5)
			vertex.append(native*point)
			uv.append(Vector2(.5+.46*sin(angle),.11+.78*t))
			colors.append(Color(.70,.76,.68) if interior else (Color(.90,.93,.86) if lip else Color.WHITE))
			if rig:
				bones.append_array(joints)
				weights.append_array(PackedFloat32Array([head_weight,neck_weight,shoulder_weight,cape_weight]))
	# Weld geometry at both seams. Matching coordinates and weights on the
	# outside, lining and binding prevent splits when the neck turns or bows.
	for ring in loops:
		var prev_ring:=posmod(ring-1,loops)*SECTIONS
		var next_ring:=(ring+1)%loops*SECTIONS
		for k in SECTIONS:
			var next:=(k+1)%SECTIONS
			var a:=ring*SECTIONS+k;var b:=ring*SECTIONS+next
			var tangent:=vertex[b]-vertex[ring*SECTIONS+posmod(k-1,SECTIONS)]
			normal.append((vertex[next_ring+k]-vertex[prev_ring+k]).cross(tangent).normalized())
			faces.append_array(PackedInt32Array([a,b,next_ring+next,a,next_ring+next,next_ring+k]))
	var data:Array=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertex;data[Mesh.ARRAY_NORMAL]=normal
	data[Mesh.ARRAY_TEX_UV]=uv;data[Mesh.ARRAY_COLOR]=colors;data[Mesh.ARRAY_INDEX]=faces
	if rig:data[Mesh.ARRAY_BONES]=bones;data[Mesh.ARRAY_WEIGHTS]=weights
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var wool:=StandardMaterial3D.new()
	wool.albedo_texture=load(DWARF_MANTLE if role=="dwarf" else MANTLE)
	wool.vertex_color_use_as_albedo=true;wool.vertex_color_is_srgb=true;wool.roughness=1.
	mesh.surface_set_material(0,wool)
	cache[key]=mesh
	return mesh

static func dress(visual:Node3D,role:String,worn:bool)->void:
	var rig:=visual.find_child("Skeleton3D",true,false) as Skeleton3D
	if not rig:return
	# The brothers already wear a skinned cowl joined to their mantle.
	if role in ["gardener","miller"] and rig.find_bone("HeadBone")>=0:return
	var garment_root:=rig.get_node_or_null("TravelHood") as MeshInstance3D
	if not garment_root:
		if not worn:return
		garment_root=MeshInstance3D.new();garment_root.name="TravelHood"
		rig.add_child(garment_root)
		garment_root.skeleton=garment_root.get_path_to(rig)
		garment_root.skin=rig.create_skin_from_rest_transforms()
	garment_root.visible=worn
	if worn:garment_root.mesh=garment(role,rig)

# An enclosed lock at the nape follows the local fold of cloth. The upper
# lining is head-weighted; the collar blends into the neck and shoulders.
static func _lining_weights(arrays:Array,hit:Dictionary)->Vector4:
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var influences:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var i:=int(hit.face_index)*3
	var a:=indices[i];var b:=indices[i+1];var c:=indices[i+2]
	var bary:=Geometry3D.get_triangle_barycentric_coords(hit.position,points[a],points[b],points[c])
	var weights:=Vector4.ZERO
	for k in 4:
		weights[k]=bary.x*influences[a*4+k]+bary.y*influences[b*4+k]+bary.z*influences[c*4+k]
	return weights

static func tuck_hair(visual:Node3D,role:String,worn:bool,shape:="hat")->void:
	if role!="bilbo":return
	var rig:=visual.find_child("Skeleton3D",true,false) as Skeleton3D
	if not rig:return
	var body:=rig.get_node_or_null("CharacterMesh") as MeshInstance3D
	if not body:
		for m:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
			if m.mesh and m.skin and m.name!="TravelHood":
				body=m;break
	if not body:return
	var natural:ArrayMesh=body.get_meta("uncapped_mesh",null) if body.has_meta("uncapped_mesh") else body.mesh
	if not natural:return
	if not worn:
		if body.has_meta("uncapped_mesh"):body.mesh=natural;body.remove_meta("uncapped_mesh")
		return
	if body.has_meta("uncapped_mesh") and body.get_meta("hair_shape","")==shape:return
	body.set_meta("hair_shape",shape)
	# Bilbo has no scalp behind his facial mesh. Preserve ALL weighted hair
	# triangles, including the nape and sideburns; press only the crown down.
	body.set_meta("uncapped_mesh",natural)
	var key:=[natural,shape]
	if not hair_cache.has(key):
		var mesh:=ArrayMesh.new()
		var to_body:=body.global_transform.affine_inverse()*rig.global_transform*rig.get_bone_global_rest(rig.find_bone(BONE))
		var inv:=to_body.affine_inverse()
		var bone:=rig.find_bone(BONE);var bind:=bone
		for i in body.skin.get_bind_count():
			if body.skin.get_bind_name(i)==BONE or body.skin.get_bind_bone(i)==bone:
				bind=i;break
		# Fit curls to the actual lining. Rays travelling out through the face
		# opening leave the authored fringe and its original skinning untouched.
		var lining:TriangleMesh
		var lining_arrays:Array
		var brow_hem:=Vector3.ZERO
		var cloth_bindings:=PackedInt32Array()
		var native:=rig.get_bone_global_rest(bone)
		var centre:=native*Vector3(0,.17,-.04)
		if shape=="hood":
			lining=TriangleMesh.new()
			var cloth:=garment(role,rig)
			lining.create_from_faces(cloth.get_faces())
			lining_arrays=cloth.surface_get_arrays(0)
			brow_hem=native.affine_inverse()*Vector3(lining_arrays[Mesh.ARRAY_VERTEX][0])
			for k in 4:
				var idx:int=lining_arrays[Mesh.ARRAY_BONES][k]
				var name:=rig.get_bone_name(idx)
				var cloth_bind:=idx
				for i in body.skin.get_bind_count():
					if body.skin.get_bind_name(i)==name or body.skin.get_bind_bone(i)==idx:
						cloth_bind=i;break
				cloth_bindings.append(cloth_bind)
		for surface in natural.get_surface_count():
			var data:=natural.surface_get_arrays(surface)
			var mat:=natural.surface_get_material(surface)
			if mat and mat.resource_name.to_lower()=="hair":
				var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var bones:PackedInt32Array=data[Mesh.ARRAY_BONES]
				var weights:PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
				for j in verts.size():
					var p:=inv*verts[j]
					if shape=="hood":
						# Comb just the top of the fringe back into the opening.
						# The lower hairline, forehead and brows keep their native shape.
						var press:=smoothstep(brow_hem.y-.106,brow_hem.y-.022,p.y)
						var tucked:=lerpf(p.z,maxf(p.z,brow_hem.z+.020),press)
						if tucked>p.z+.0001:
							p.z=tucked
							verts[j]=to_body*p
							for k in 4:
								bones[4*j+k]=bind if k==0 else 0
								weights[4*j+k]=1. if k==0 else 0.
						var target:=native*p
						var ray:=centre.direction_to(target)
						var contact:=lining.intersect_ray(centre,ray)
						if contact.is_empty():continue
						var radius:=centre.distance_to(target)
						var clearance:=centre.distance_to(contact.position)-.012
						if radius>clearance:p=native.affine_inverse()*(centre+ray*clearance)
						var cloth_weights:=_lining_weights(lining_arrays,contact)
						for k in 4:
							bones[4*j+k]=cloth_bindings[k]
							weights[4*j+k]=cloth_weights[k]
					elif shape in ["mask_creeper","mask_brick"]:
						# The spring bones normally lift loose curls behind Bilbo.
						# Inside cloth or a rigid mask they follow the head instead.
						p.x*=.74;p.z=-.08+(p.z+.08)*.47
						p.y=minf(.26,p.y*.82)
						for k in 4:
							bones[4*j+k]=bind if k==0 else 0
							weights[4*j+k]=1. if k==0 else 0.
					elif p.y>.14:
						var press:=smoothstep(.14,.44,p.y)
						p.y-=.170*press;p.x*=1.-.073*press;p.z-=.035*press
					verts[j]=to_body*p
				data[Mesh.ARRAY_VERTEX]=verts
				data[Mesh.ARRAY_BONES]=bones
				data[Mesh.ARRAY_WEIGHTS]=weights
			elif shape=="hood" and mat and mat.resource_name=="velvet":
				var cape_id:=rig.find_bone("Bilbo_Bone_Cape_Hood")
				for i in body.skin.get_bind_count():
					if body.skin.get_bind_name(i)=="Bilbo_Bone_Cape_Hood":
						cape_id=i;break
				var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var bones:PackedInt32Array=data[Mesh.ARRAY_BONES]
				var weights:PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
				for j in verts.size():
					for k in 4:
						if bones[4*j+k]==cape_id:
							var w:=weights[4*j+k];var p:=inv*verts[j]
							p.z-=.072*w;p.y-=.018*w;p.x*=1.-.05*w
							verts[j]=to_body*p
				data[Mesh.ARRAY_VERTEX]=verts
			mesh.add_surface_from_arrays(natural.surface_get_primitive_type(surface),data)
			mesh.surface_set_material(surface,mat)
			mesh.surface_set_name(surface,natural.surface_get_name(surface))
		hair_cache[key]=mesh
	body.mesh=hair_cache[key]
