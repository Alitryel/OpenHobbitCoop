extends Node3D
## Mail uses Bilbo's existing leather belt pouch. Companions borrow the same
## pouch on the same animated joint. All positions below are in its bind pose.
const JOINT := "Bilbo_Bone_Bag"
const LEATHER := preload("res://ch01_actors/post_satchel.res")
const HOOK := Vector3(.53, 1.266, .055)
const LOOP_TOP := Vector3(.245, .698, -.091)
const OUTFIT_OFFSET := {"dwarf": .035, "gardener": -.012, "miller": -.004}

var envelopes: Array[MeshInstance3D] = []

func build(include_leather: bool) -> void:
	if include_leather:
		var pouch := MeshInstance3D.new()
		pouch.name = "LeatherPouch"
		pouch.mesh = LEATHER
		add_child(pouch)
	# Each envelope is inserted well below the lip. Slightly different angles
	# leave the exposed folds identifiable when all three share one pocket.
	var notes := [
		[Vector3(.266, .689, -.083), -.065, Color("#a83e28")],
		[Vector3(.256, .703, -.102), .072, Color("#63744d")],
		[Vector3(.246, .718, -.074), -.115, Color("#9a6330")],
	]
	for i in notes.size():
		var envelope := MeshInstance3D.new()
		envelope.name = "Envelope%d" % (i + 1)
		envelope.mesh = _folded_envelope(notes[i][2])
		envelope.transform = Transform3D(Basis(Vector3.UP, PI * .5) * Basis(Vector3.BACK, notes[i][1]), notes[i][0])
		add_child(envelope)
		envelopes.append(envelope)

func set_delivered(count: int) -> void:
	for i in envelopes.size():
		envelopes[i].visible = i >= count

func place_on_peg() -> void:
	var turn := Basis(Vector3.UP, -PI * .5).scaled(Vector3.ONE * 1.12)
	transform = Transform3D(turn, HOOK - turn * LOOP_TOP)

func fit_to(rig: Skeleton3D, outfit: String, joint:=JOINT) -> void:
	var bind := rig.get_bone_global_rest(rig.find_bone(joint))
	var offset:=Vector3.RIGHT * float(OUTFIT_OFFSET.get(outfit, 0.0))
	if joint=="HipDummy":offset=Vector3(.18,.34,.04)
	transform = bind.affine_inverse() * Transform3D(Basis.IDENTITY, offset)

func _folded_envelope(seal: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = .93
	surface.set_material(material)
	var a := Vector3(-.102, -.071, 0)
	var b := Vector3(.102, -.071, 0)
	var c := Vector3(.102, .071, 0)
	var d := Vector3(-.102, .071, 0)
	var tip := Vector3(.006, .009, .0015)
	_triangle(surface, a, b, tip, Color("#cbb187"))
	_triangle(surface, a, tip, d, Color("#dcc69e"))
	_triangle(surface, b, c, tip, Color("#d7be96"))
	_triangle(surface, c, d, tip + Vector3.BACK * .0008, Color("#efddb8"))
	var back := Vector3.FORWARD * .004
	_triangle(surface, a+back, d+back, c+back, Color("#e4cea8"))
	_triangle(surface, a+back, c+back, b+back, Color("#e4cea8"))
	var rim: Array[Vector3] = [a, b, c, d]
	for i in 4:
		var v := rim[i]
		var next := rim[(i+1)%4]
		_triangle(surface, v, v+back, next+back, Color("#b59b77"))
		_triangle(surface, v, next+back, next, Color("#b59b77"))
	var stamp := Vector3(.007, .017, .004)
	for i in 8:
		var angle := TAU * i / 8.
		var next_angle := TAU * (i+1) / 8.
		var p := stamp + Vector3(cos(angle)*.014, sin(angle)*.013, 0)
		var q := stamp + Vector3(cos(next_angle)*.014, sin(next_angle)*.013, 0)
		_triangle(surface, p, q, stamp+Vector3.BACK*.004, seal)
	surface.index()
	return surface.commit()

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	for v in [a,c,b]:
		st.set_color(color)
		st.set_normal(normal)
		st.add_vertex(v)
