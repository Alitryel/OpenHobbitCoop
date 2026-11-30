extends RefCounted

const AXE_SWING := "party/dwarf_swing"
const AXE_FOLLOW := "party/dwarf_crosscut"
const AXE_FINISH := "party/dwarf_overhead"
const BALIN_MOVES := preload("res://party_arms/balin_moves.res")
const DWARF := preload("res://party_arms/dwarf_swing.json")
const PROPS := preload("res://ch01_actors/props.json")
const GLOW := preload("res://party_arms/sting_blade.gdshader")
const MODELS := {
	"dwarf":"res://ch01_actors/dwarf_axe.glb",
	"gardener":"res://party_arms/field_bow.tscn",
	"miller":"res://ch01_actors/dwarf_axe.glb"
}
const NODES := {"dwarf":"DwarfBattleAxe","gardener":"KiliBow","miller":"FiliAxe"}
const ITEMS := {
	"dwarf":["Топор Балина","dwarf_axe",1,"Балин держит топор в левой руке и бьёт широким взмахом."],
	"gardener":["Лук Кили","kili_bow",1,"Короткий лук. ЛКМ — выстрелить, F — прицелиться. Кили носит собственные стрелы."],
	"miller":["Топор Фили","dwarf_axe",1,"Боевой топор гнома. Фили переносит вес на переднюю ногу и ведёт лезвие широкой дугой."]
}

static func is_axe_clip(clip:String)->bool:
	return clip in [AXE_SWING, AXE_FOLLOW, AXE_FINISH]

static func attach_axe_animation(player:AnimationPlayer, skeleton:Skeleton3D) -> void:
	if player.has_animation(AXE_SWING):return
	var clip:=Animation.new()
	clip.length=(int(DWARF.data.frames)-1)/float(DWARF.data.fps)
	var base:=player.get_node(player.root_node)
	var prefix:=str(base.get_path_to(skeleton))+":"
	for bone:String in DWARF.data.rotations:
		var track:=clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath(prefix+bone))
		var keys:Array=DWARF.data.rotations[bone]
		for i in keys.size():
			var q:Array=keys[i]
			clip.rotation_track_insert_key(track,i/30.,Quaternion(q[0],q[1],q[2],q[3]).normalized())
	var root_track:=clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(root_track,NodePath(prefix+"Bilbo_Dummy_Root"))
	for i in DWARF.data.root.size():
		var v:Array=DWARF.data.root[i]
		clip.position_track_insert_key(root_track,i/30.,Vector3(v[0],v[1],v[2]))
	var library:=AnimationLibrary.new()
	library.add_animation("dwarf_swing",clip)
	# The real bones/weapon are driven by the native Balin player. These two
	# clocks preserve the same seconds on the host and replicated characters.
	for pair in [["dwarf_crosscut","Crosscut"],["dwarf_overhead","Overhead"]]:
		var timeline:=Animation.new()
		timeline.length=BALIN_MOVES.get_animation(pair[1]).length
		library.add_animation(pair[0],timeline)
	player.add_animation_library("party",library)

static func install_glow(holder:Node3D,blade_scale:=1.)->ShaderMaterial:
	var mesh:MeshInstance3D=holder if holder is MeshInstance3D else holder.find_children("*","MeshInstance3D",true,false)[0]
	var base:=mesh.get_active_material(0) as StandardMaterial3D
	if not base:return null
	var glow:=ShaderMaterial.new()
	glow.shader=GLOW
	glow.set_shader_parameter("original_paint",base.albedo_texture)
	glow.set_shader_parameter("blade_scale",blade_scale)
	mesh.set_surface_override_material(0,glow)
	return glow

static func icon(role:String)->Texture2D:
	if not ITEMS.has(role):return null
	return load("res://party_arms/"+str(ITEMS[role][1])+".webp")

static func hit_segment(role:String,weapon_world:Transform3D)->PackedVector3Array:
	match role:
		"dwarf","miller":return [weapon_world*Vector3(.499,0,1.090),weapon_world*Vector3(.290,0,1.441)]
	return []

