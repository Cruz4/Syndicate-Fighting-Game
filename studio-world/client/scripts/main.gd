extends Node

func _ready() -> void:
	# change_scene during _ready can hit "parent busy" — defer one frame.
	call_deferred("_go_lobby")

func _go_lobby() -> void:
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
