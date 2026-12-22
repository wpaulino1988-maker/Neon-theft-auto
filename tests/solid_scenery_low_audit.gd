extends "res://tests/solid_scenery_audit.gd"
## The same checks on the Low preset, which batches wider and draws less far.


func _prepare() -> void:
	SettingsManager.graphics_quality = "low"


func _audit_name() -> String:
	return "solid_scenery_low_audit"
