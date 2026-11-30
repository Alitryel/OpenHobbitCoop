extends RefCounted

const PIECES := {"bilbo":"outfit_bilbo","dwarf":"outfit_dwarf","gardener":"outfit_gardener","miller":"outfit_miller"}
const ROOT := "res://campaign/interface/outfits/"
# wear() skips unchanged looks. Keep overrides on the dressed mesh so a removed
# character can release its material and textures when the party changes.
static func _dyed(source:StandardMaterial3D, pattern:String)->StandardMaterial3D:
	var cloth:=source.duplicate() as StandardMaterial3D
	cloth.albedo_texture=load(ROOT+pattern+".webp")
	return cloth

static func _fit(body:MeshInstance3D, count:int, pattern:String)->void:
	if not body or not body.mesh:return
	var old:Array=body.get_meta("travel_dyes",[])
	for surface:int in old:
		if surface<body.mesh.get_surface_count():
			body.set_surface_override_material(surface,null)
	if pattern.is_empty():
		if body.has_meta("travel_dyes"):body.remove_meta("travel_dyes")
		return
	var changed:Array[int]=[]
	for surface in mini(count,body.mesh.get_surface_count()):
		var source:=body.mesh.surface_get_material(surface) as StandardMaterial3D
		if source and source.albedo_texture:
			body.set_surface_override_material(surface,_dyed(source,pattern))
			changed.append(surface)
	body.set_meta("travel_dyes",changed)

static func wear(visual:Node3D, role:String, item:String, raised_hood:=false)->void:
	var enabled:bool=not item.is_empty() and PIECES.get(role)==item
	var body:=visual.find_child("CharacterMesh",true,false) as MeshInstance3D
	var hood:=visual.find_child("TravelHood",true,false) as MeshInstance3D
	if not body:return
	var pattern:=role if enabled else ""
	if raised_hood and role in ["gardener","miller"]:
		pattern=role+("_coat_hood" if enabled else "_hood")
	var look:=[body.mesh,pattern,hood.mesh if hood else null]
	if body.get_meta("travelling_look",[])==look:return
	body.set_meta("travelling_look",look)
	_fit(body,3 if role=="bilbo" else 1,pattern)
	if hood:_fit(hood,1,role+"_hood" if enabled and role in ["bilbo","dwarf"] else "")
