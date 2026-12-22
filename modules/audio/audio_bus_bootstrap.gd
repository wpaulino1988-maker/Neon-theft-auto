class_name AudioBusBootstrap
extends Node
## Programmatically ensures Ambient, Vehicle, and WorldSFX buses exist on
## AudioServer (without modifying default_bus_layout.tres) and manages
## enclosure reverb, low-pass filtering, and ambient damping effects.

const BUS_AMBIENT := &"Ambient"
const BUS_VEHICLE := &"Vehicle"
const BUS_WORLD_SFX := &"WorldSFX"

var _vehicle_reverb: AudioEffectReverb = null
var _vehicle_lowpass: AudioEffectLowPassFilter = null
var _ambient_damp: AudioEffectAmplify = null

var _current_reverb_wet: float = 0.0
var _current_lpf_hz: float = 20500.0
var _current_ambient_damp_db: float = 0.0

func _ready() -> void:
	add_to_group(&"audio_bus_bootstrap")
	ensure_buses_and_effects()

func ensure_buses_and_effects() -> void:
	var ambient_idx := _ensure_bus(BUS_AMBIENT)
	var vehicle_idx := _ensure_bus(BUS_VEHICLE)
	var world_sfx_idx := _ensure_bus(BUS_WORLD_SFX)
	# Tyres, splashes and wind follow Vehicle Volume, wildlife follows SFX Volume.
	if AudioServer.get_bus_index(&"Vehicles") >= 0:
		AudioServer.set_bus_send(vehicle_idx, &"Vehicles")
	if AudioServer.get_bus_index(&"SFX") >= 0:
		AudioServer.set_bus_send(world_sfx_idx, &"SFX")

	_vehicle_reverb = null
	_vehicle_lowpass = null
	for i in AudioServer.get_bus_effect_count(vehicle_idx):
		var fx := AudioServer.get_bus_effect(vehicle_idx, i)
		if fx is AudioEffectReverb and _vehicle_reverb == null:
			_vehicle_reverb = fx as AudioEffectReverb
		elif fx is AudioEffectLowPassFilter and _vehicle_lowpass == null:
			_vehicle_lowpass = fx as AudioEffectLowPassFilter

	if _vehicle_reverb == null:
		_vehicle_reverb = AudioEffectReverb.new()
		_vehicle_reverb.wet = 0.0
		_vehicle_reverb.room_size = 0.65
		_vehicle_reverb.damping = 0.35
		_vehicle_reverb.spread = 0.85
		AudioServer.add_bus_effect(vehicle_idx, _vehicle_reverb)

	if _vehicle_lowpass == null:
		_vehicle_lowpass = AudioEffectLowPassFilter.new()
		_vehicle_lowpass.cutoff_hz = 20500.0
		AudioServer.add_bus_effect(vehicle_idx, _vehicle_lowpass)

	_ambient_damp = null
	for i in AudioServer.get_bus_effect_count(ambient_idx):
		var fx := AudioServer.get_bus_effect(ambient_idx, i)
		if fx is AudioEffectAmplify:
			_ambient_damp = fx as AudioEffectAmplify
			break
	if _ambient_damp == null:
		_ambient_damp = AudioEffectAmplify.new()
		_ambient_damp.volume_db = 0.0
		AudioServer.add_bus_effect(ambient_idx, _ambient_damp)

func _ensure_bus(bus_name: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")
	return idx

func set_enclosure_reverb(amount: float, delta: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	var t := clampf(delta * 5.0, 0.0, 1.0)
	_current_reverb_wet = lerpf(_current_reverb_wet, lerpf(0.0, 0.45, a), t)
	_current_lpf_hz = lerpf(_current_lpf_hz, lerpf(20500.0, 4200.0, a), t)
	if _vehicle_reverb != null:
		_vehicle_reverb.wet = _current_reverb_wet
	if _vehicle_lowpass != null:
		_vehicle_lowpass.cutoff_hz = _current_lpf_hz

func set_ambient_damping(amount: float, delta: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	var t := clampf(delta * 5.0, 0.0, 1.0)
	_current_ambient_damp_db = lerpf(_current_ambient_damp_db, -6.0 * a, t)
	if _ambient_damp != null:
		_ambient_damp.volume_db = _current_ambient_damp_db
