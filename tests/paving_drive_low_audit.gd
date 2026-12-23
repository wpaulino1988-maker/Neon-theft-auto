extends "res://tests/paving_drive_audit.gd"
## The same on Low, the level for the laptop: bigger slabs and wider strips.


func _ready() -> void:
	SettingsManager.graphics_quality = "low"
	super()
