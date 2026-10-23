class_name ForgeSession
extends RefCounted
## Admin lives in user:// so copying the game folder does not unlock the creator.

static var admin := false


static func load_disk() -> void:
	admin = bool(ForgeSlots._read("user://forge_admin.json").get("admin", false))


static func grant() -> void:
	admin = true
	ForgeSlots._write("user://forge_admin.json", {"admin": true})
