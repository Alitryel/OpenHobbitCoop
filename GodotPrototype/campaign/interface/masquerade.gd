extends RefCounted

const IDS := ["mask_creeper","mask_brick","hat_fungus"]
const PIXELS := preload("res://campaign/interface/satchel/mask_pixels.webp")
const FACE := preload("res://campaign/interface/satchel/mask_toy_face.webp")
const FIT := {"bilbo":[.285,.48,-.044],"dwarf":[.336,.57,-.13],"miller":[.342,.585,-.105],"gardener":[.342,.585,-.105]}

static func material(color:Color, texture:Texture2D=null)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=color;m.roughness=.83
	m.albedo_texture=texture
	return m

static func piece(parent:Node3D,mesh:Mesh,mat:Material)->MeshInstance3D:
	var v:=MeshInstance3D.new();v.mesh=mesh;v.material_override=mat;parent.add_child(v);return v

static func cube(root:Node3D)->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces:=[[Vector3(-1,1,-1),Vector3(1,1,-1),Vector3(1,-1,-1),Vector3(-1,-1,-1)],
		[Vector3(1,1,-1),Vector3(1,1,1),Vector3(1,-1,1),Vector3(1,-1,-1)],
		[Vector3(1,1,1),Vector3(-1,1,1),Vector3(-1,-1,1),Vector3(1,-1,1)],
		[Vector3(-1,1,1),Vector3(-1,1,-1),Vector3(-1,-1,-1),Vector3(-1,-1,1)],
		[Vector3(-1,1,1),Vector3(1,1,1),Vector3(1,1,-1),Vector3(-1,1,-1)],
		[Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,-1,1),Vector3(-1,-1,1)]]
	var tex:=[Vector2(.002,.002),Vector2(.998,.002),Vector2(.998,.998),Vector2(.002,.998)]
	for f in faces.size():
		for i in [0,2,1,0,3,2]:
			st.set_uv(Vector2((f+tex[i].x)/6.,tex[i].y))
			st.add_vertex(faces[f][i])
	st.generate_normals()
	var m:=material(Color.WHITE,PIXELS)
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	piece(root,st.commit(),m)

static func turned(root:Node3D,rows:Array,mat:Material)->MeshInstance3D:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows.size()-1:
		for k in 48:
			for edge in [[0,0],[0,1],[1,1],[0,0],[1,1],[1,0]]:
				var i:int=j+edge[1];var u:float=(k+edge[0])/48.
				var a:=u*TAU
				var p:Vector2=rows[i]
				st.set_uv(Vector2(u,clampf((1.-p.y)*.5,0.,1.)))
				st.add_vertex(Vector3(sin(a)*p.x,p.y,cos(a)*p.x))
	st.generate_normals()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return piece(root,st.commit(),mat)

static func figurine(root:Node3D)->void:
	var rows:=[Vector2(.0,-.96),Vector2(.80,-.96),Vector2(.94,-.89),Vector2(1.,-.77),
		Vector2(1.,.77),Vector2(.96,.87),Vector2(.82,.96),Vector2(.01,.96)]
	var plastic:=material(Color.WHITE,FACE);plastic.roughness=.36
	turned(root,rows,plastic)
	var stud:=material(Color("#f5ba22"));stud.roughness=.37
	turned(root,[Vector2(.38,.95),Vector2(.38,1.20),Vector2(.35,1.23),Vector2(.265,1.23),Vector2(.262,1.09),Vector2(.01,1.09)],stud)

static func fungus(root:Node3D)->void:
	var gills:=material(Color("#e6c59b"))
	turned(root,[Vector2(.38,-.15),Vector2(.40,.11),Vector2(.96,.13),Vector2(1.02,.19)],gills)
	var crown:=material(Color("#b33221"))
	turned(root,[Vector2(1.02,.185),Vector2(1.0,.28),Vector2(.88,.43),Vector2(.66,.57),Vector2(.41,.67),Vector2(.18,.72),Vector2(.003,.73)],crown)
	var vein:=SurfaceTool.new();vein.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 50:
		var a:=i*TAU/50.
		for step in [[.37,0.],[.98,-.012],[.98,.012]]:
			var rad:float=step[0];var angle:float=a+step[1];vein.add_vertex(Vector3(sin(angle)*rad,.085+.075*rad,cos(angle)*rad))
	vein.generate_normals()
	var lines:=material(Color("#98724f"));lines.cull_mode=BaseMaterial3D.CULL_DISABLED
	piece(root,vein.commit(),lines)
	var patch:=SphereMesh.new();patch.radius=1.;patch.height=2.;patch.radial_segments=8;patch.rings=3
	var cream:=material(Color("#f4dfb6"))
	var rng:=RandomNumberGenerator.new();rng.seed=783
	for ring in [[.22,4,.70],[.54,7,.62],[.82,10,.46]]:
		for i in int(ring[1]):
			var a:float=i*TAU/float(ring[1])+float(ring[0])*4.+rng.randf_range(-.10,.10)
			var radial:=Vector3(sin(a),0,cos(a))
			var n:=piece(root,patch,cream)
			n.position=radial*float(ring[0])+Vector3.UP*float(ring[2])
			var size:=rng.randf_range(.047,.095)
			n.scale=Vector3(size,.025,size*.85);n.rotate(radial.cross(Vector3.UP).normalized(),.45)

static func feather_cap(root:Node3D)->void:
	var wool:=material(Color.WHITE,load("res://campaign/interface/outfits/felt.webp"))
	turned(root,[Vector2(.78,.02),Vector2(1.03,.12),Vector2(1.10,.26),Vector2(.94,.52),Vector2(.63,.68),Vector2(.01,.72)],wool)
	turned(root,[Vector2(.77,-.07),Vector2(.82,-.04),Vector2(.86,.09),Vector2(.80,.14)],material(Color("#654831")))
	var feather:=SurfaceTool.new();feather.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot:=Vector3(.72,.02,-.29)
	var tip:=Vector3(1.24,1.18,-.04)
	for i in 12:
		var t:=i/12.
		var u:=(i+1)/12.
		var mid:=foot.lerp(tip,t)
		var top:=foot.lerp(tip,u)
		for side:int in [-1,1]:
			var offset:=Vector3(-.89*side,.30,.41*side)
			var rim0:=mid+offset*.18*sin(t*PI)
			var rim1:=top+offset*.18*sin(u*PI)
			for v in [mid,rim0,rim1,mid,rim1,top]:
				feather.set_color(Color("#e1c389") if side==1 else Color("#a47a46"))
				feather.add_vertex(v)
	feather.generate_normals()
	var plume:=material(Color.WHITE);plume.vertex_color_use_as_albedo=true;plume.cull_mode=BaseMaterial3D.CULL_DISABLED
	piece(root,feather.commit(),plume)
	var clasp:=SphereMesh.new();clasp.radius=.072;clasp.height=.144;clasp.radial_segments=10;clasp.rings=4
	var brooch:=piece(root,clasp,material(Color("#bb9352")))
	brooch.position=foot;brooch.scale=Vector3(1.,.8,.64)

static func build(id:String)->Node3D:
	var v:=Node3D.new()
	match id:
		"mask_creeper":cube(v)
		"mask_brick":figurine(v)
		"hat_fungus":fungus(v)
		"feather_cap":feather_cap(v)
	return v

static func wear(visual:Node3D,role:String,id:String)->void:
	var rig:=visual.find_child("Skeleton3D",true,false) as Skeleton3D
	if not rig:return
	var hook:=rig.get_node_or_null("Masquerade") as BoneAttachment3D
	if id not in IDS and id!="feather_cap":
		if hook:hook.hide()
		return
	if not hook:
		hook=BoneAttachment3D.new();hook.name="Masquerade";hook.bone_name="HeadBone" if rig.find_bone("HeadBone")>=0 else "Bilbo_Bone_Head";rig.add_child(hook)
	if hook.get_meta("id","")!=id:
		for old in hook.get_children():hook.remove_child(old);old.queue_free()
		hook.add_child(build(id));hook.set_meta("id",id)
	var fit:Array=FIT.get(role,FIT.bilbo)
	var m:Node3D=hook.get_child(0)
	if id=="feather_cap":
		m.scale=Vector3(fit[0]*1.18,.29,fit[0]*1.28)
		m.position=Vector3(0.,.25 if role!="dwarf" else .26,fit[2]);m.rotation_degrees=Vector3(-3,8,-7)
	elif id=="hat_fungus":
		m.scale=Vector3(fit[0]*1.55,.34,fit[0]*1.60)
		m.position=Vector3(0.,.226 if role!="dwarf" else .232,fit[2]);m.rotation_degrees=Vector3(1,12,-6)
	else:
		m.scale=Vector3(fit[0]*1.12,fit[1]*.62,fit[0]*1.24)
		m.position=Vector3(0.,.153,fit[2]);m.rotation=Vector3.ZERO
	hook.show()
