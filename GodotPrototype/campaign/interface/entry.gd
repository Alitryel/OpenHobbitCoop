extends RefCounted

const SAVE_PATH:="user://hobbiton_chapter_01.save"
const CAMPAIGN:="res://campaign/campaign.tscn"

static func saved_chapter(path:=SAVE_PATH) -> String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file:return "ch00"
	var saved=file.get_var(false)
	if not saved is Dictionary:return "ch00"
	return str(saved.get("campaign",{}).get("chapter","ch01"))
