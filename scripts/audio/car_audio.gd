class_name CarAudio
extends Node
## Studio-grade multi-band supercar audio engine for Moonlight Society.
## - 6 real recorded CC0 multi-RPM engine loops (loop_0..loop_5.wav) + sub-exhaust rumble
## - Per-car acoustic profiles (Ferrari F8 V8, BMW M4 S58, Aventador V12, GT-R R35 VR38)
## - Crisp, realistic exhaust crackles & burbles on normal shifts, downshifts & lift-off
## - Massive Nitro Backfire ("Backshots") EXCLUSIVELY when shifting while Nitro is active!
## - Rich concrete Tunnel Hall Reverb in tunnels, parking decks & under any overhead roof!

var target_car: CarController
var city_builder: CityBuilder
var police_siren_intensity: float = 0.0
var on_foot_distance_attenuation: float = 1.0

const SAMPLE_RATE := 22050
const ENGINE_BAND_PATHS: Array[String] = [
	"res://assets/audio/engine/loop_0.wav",
	"res://assets/audio/engine/loop_1.wav",
	"res://assets/audio/engine/loop_2.wav",
	"res://assets/audio/engine/loop_3.wav",
	"res://assets/audio/engine/loop_4.wav",
	"res://assets/audio/engine/loop_5.wav",
]
const F8_BAND_PATHS: Array[String] = [
	"res://assets/audio/engine/f8_loop_0.wav",
	"res://assets/audio/engine/f8_loop_1.wav",
	"res://assets/audio/engine/f8_loop_2.wav",
	"res://assets/audio/engine/f8_loop_3.wav",
	"res://assets/audio/engine/f8_loop_4.wav",
	"res://assets/audio/engine/f8_loop_5.wav",
]
const F8_BAND_RPMS: Array[float] = [1100.0, 2150.0, 3400.0, 4800.0, 6200.0, 7600.0]
const M4_BAND_PATHS: Array[String] = [
	"res://assets/audio/engine/m4_loop_0.wav",
	"res://assets/audio/engine/m4_loop_1.wav",
	"res://assets/audio/engine/m4_loop_2.wav",
	"res://assets/audio/engine/m4_loop_3.wav",
	"res://assets/audio/engine/m4_loop_4.wav",
	"res://assets/audio/engine/m4_loop_5.wav",
]
const M4_BAND_RPMS: Array[float] = [1100.0, 2200.0, 3500.0, 4900.0, 6300.0, 7700.0]
const LAMBO_BAND_PATHS: Array[String] = [
	"res://assets/audio/engine/lambo_loop_0.wav",
	"res://assets/audio/engine/lambo_loop_1.wav",
	"res://assets/audio/engine/lambo_loop_2.wav",
	"res://assets/audio/engine/lambo_loop_3.wav",
	"res://assets/audio/engine/lambo_loop_4.wav",
	"res://assets/audio/engine/lambo_loop_5.wav",
]
const LAMBO_BAND_RPMS: Array[float] = [1100.0, 2150.0, 3450.0, 4850.0, 6300.0, 7800.0]
const SUB_EXHAUST_PATH := "res://assets/audio/engine/sub_exhaust_loop.wav"
const SHIFT_SOFT_PATH := "res://assets/audio/engine/shift_crackle_soft.wav"
const SHIFT_BANG_PATHS: Array[String] = [
	"res://assets/audio/engine/shift_bang_1.wav",
	"res://assets/audio/engine/shift_bang_2.wav",
	"res://assets/audio/engine/shift_bang_3.wav",
]
const CRACKLE_PATHS: Array[String] = [
	"res://assets/audio/engine/crackle_1.wav",
	"res://assets/audio/engine/crackle_2.wav",
	"res://assets/audio/engine/crackle_3.wav",
	"res://assets/audio/engine/crackle_4.wav",
]
const TURBO_FLUTTER_PATH := "res://assets/audio/engine/turbo_flutter.wav"

const CAR_PROFILES: Dictionary = {
	"e_scooter": {
		"bank": "mech",
		"bank_pitch_mult": 1.0,
		"bank_mix": 0.0,
		"mech_mix": 0.08,
		"pitch_mult": 1.48,
		"sub_gain": 0.0,
		"turbo_gain": 0.16,
		"has_turbo": false,
		"has_shift_pop": false,
		"crackle_gain": 0.0,
		"crackle_pitch": 1.0,
		"drive_max": 0.01,
	},
	"peugeot_106_rallye": {
		"bank": "mech",
		"bank_pitch_mult": 1.0,
		"bank_mix": 0.0,
		"mech_mix": 0.68,
		"pitch_mult": 1.06,
		"sub_gain": 0.18,
		"turbo_gain": 0.0,
		"has_turbo": false,
		"has_shift_pop": false,
		"crackle_gain": 0.0,
		"crackle_pitch": 1.15,
		"drive_max": 0.10,
	},
	"ferrari_f8_lbwk": {
		"bank": "f8",
		"bank_pitch_mult": 0.86, # Rich, velvety Italian F8 V8 howl (ZERO chipmunk pitch!)
		"bank_mix": 0.56,
		"mech_mix": 0.58,
		"pitch_mult": 0.96,
		"sub_gain": 0.42,
		"turbo_gain": 0.11,
		"has_turbo": true,
		"crackle_gain": 0.56,
		"crackle_pitch": 1.09, # Real recorded exhaust crackle (slightly higher Italian titanium tone)
		"drive_max": 0.24,
	},
	"bmw_m4_redeyes": {
		"bank": "m4",
		"bank_pitch_mult": 0.90, # Deep raspy German S55/S58 Inline-6 snarl!
		"bank_mix": 0.64,
		"mech_mix": 0.50,
		"pitch_mult": 0.92,
		"sub_gain": 0.48,
		"turbo_gain": 0.15,
		"has_turbo": true,
		"crackle_gain": 0.64,
		"crackle_pitch": 0.94, # Real recorded exhaust crackle (deeper German M Sport+ tone)
		"drive_max": 0.30,
	},
	"lamborghini_aventador": {
		"bank": "lambo",
		"bank_pitch_mult": 0.94, # Dedicated thunderous singing Lamborghini exotic roar!
		"bank_mix": 0.68,
		"mech_mix": 0.46,
		"pitch_mult": 1.02,
		"sub_gain": 0.46,
		"turbo_gain": 0.0,
		"has_turbo": false,
		"crackle_gain": 0.68,
		"crackle_pitch": 1.05, # Real recorded exhaust crackle (signature Lambo crisp burst!)
		"drive_max": 0.28,
	},
	"gtr_r35_midnight": {
		"bank": "mech",
		"bank_pitch_mult": 1.0,
		"bank_mix": 0.0,
		"mech_mix": 1.0,
		"pitch_mult": 0.87,
		"sub_gain": 0.58,
		"turbo_gain": 0.20,
		"has_turbo": true,
		"crackle_gain": 0.60,
		"crackle_pitch": 0.90, # Real recorded exhaust crackle (deep JDM titanium tone)
		"drive_max": 0.30,
	},
}

var _band_players: Array[AudioStreamPlayer] = []
var _f8_band_players: Array[AudioStreamPlayer] = []
var _m4_band_players: Array[AudioStreamPlayer] = []
var _lambo_band_players: Array[AudioStreamPlayer] = []
var _sub_player: AudioStreamPlayer
var _turbo_player: AudioStreamPlayer
var _screech_player: AudioStreamPlayer
var _nitro_player: AudioStreamPlayer
var _siren_player: AudioStreamPlayer
var _flutter_player: AudioStreamPlayer
var _crackle_player: AudioStreamPlayer
var _crackle_fade: float = 0.0
var _crackle_target_gain: float = 0.0
var _ui_player: AudioStreamPlayer
var _fx_pool: Array[AudioStreamPlayer] = []
var _fx_pool_idx: int = 0

var _shift_soft_stream: AudioStreamWAV
var _shift_bang_streams: Array[AudioStreamWAV] = []
var _crackle_streams: Array[AudioStreamWAV] = []
var _blip_stream: AudioStreamWAV
var _crash_stream: AudioStreamWAV
var _repair_stream: AudioStreamWAV
var _thunder_stream: AudioStreamWAV
var _thunder_player: AudioStreamPlayer

# Live DSP Bus effects
var _engine_bus_name: String = "EngineBus"
var _exhaust_bus_name: String = "ExhaustFXBus"
var _engine_lp: AudioEffectLowPassFilter
var _engine_drive: AudioEffectDistortion
var _engine_reverb: AudioEffectReverb
var _fx_reverb: AudioEffectReverb

# Dynamic acoustic state
var _prev_throttle: float = 0.0
var _prev_gear: int = 1
var _smooth_load: float = 0.25
var _smooth_shift_cut: float = 1.0
var _shift_cut_timer: float = 0.0
var _overrun_pops_left: int = 0
var _overrun_next_pop_timer: float = 0.0
var _overrun_cooldown: float = 0.0
var _flutter_cooldown: float = 0.0
var _throttle_hold_time: float = 0.0
var _roof_check_counter: int = 0
var _roof_overhead: bool = false
var current_tunnel_reverb: float = 0.0
var last_shift_was_nitro_bang: bool = false


func _ready() -> void:
	_setup_audio_buses()
	_load_engine_and_exhaust_assets()

	_turbo_player = _make_loop_player(_gen_turbo_whine_loop(), _engine_bus_name)
	_screech_player = _make_loop_player(_gen_screech_loop(), "Master")
	_nitro_player = _make_loop_player(_gen_nitro_loop(), _exhaust_bus_name)
	_siren_player = _make_loop_player(_gen_siren_loop(), "Master")

	_blip_stream = _gen_ui_blip(880.0, 0.12)
	_crash_stream = _gen_crash_impact_wav()
	_repair_stream = _gen_repair_wrench_wav()
	_thunder_stream = _gen_thunder_wav()
	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.stream = _thunder_stream
	add_child(_thunder_player)
	_ui_player = AudioStreamPlayer.new()
	_ui_player.stream = _blip_stream
	add_child(_ui_player)

	for i in range(6):
		var fp := AudioStreamPlayer.new()
		fp.bus = _exhaust_bus_name
		add_child(fp)
		_fx_pool.append(fp)


func _setup_audio_buses() -> void:
	var eng_idx := AudioServer.get_bus_index(_engine_bus_name)
	if eng_idx == -1:
		AudioServer.add_bus()
		eng_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(eng_idx, _engine_bus_name)
		AudioServer.set_bus_send(eng_idx, "Master")

		_engine_lp = AudioEffectLowPassFilter.new()
		_engine_lp.cutoff_hz = 2400.0
		_engine_lp.resonance = 0.56
		AudioServer.add_bus_effect(eng_idx, _engine_lp)

		_engine_drive = AudioEffectDistortion.new()
		_engine_drive.mode = AudioEffectDistortion.MODE_OVERDRIVE
		_engine_drive.drive = 0.12
		_engine_drive.post_gain = 1.2
		AudioServer.add_bus_effect(eng_idx, _engine_drive)

		_engine_reverb = AudioEffectReverb.new()
		_engine_reverb.room_size = 0.34
		_engine_reverb.damping = 0.65
		_engine_reverb.predelay_msec = 24.0
		_engine_reverb.spread = 1.0
		_engine_reverb.wet = 0.06
		_engine_reverb.dry = 0.96
		AudioServer.add_bus_effect(eng_idx, _engine_reverb)

		var comp := AudioEffectCompressor.new()
		comp.threshold = -9.0
		comp.ratio = 3.2
		comp.attack_us = 1200.0
		comp.release_ms = 90.0
		AudioServer.add_bus_effect(eng_idx, comp)

	var fx_idx := AudioServer.get_bus_index(_exhaust_bus_name)
	if fx_idx == -1:
		AudioServer.add_bus()
		fx_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(fx_idx, _exhaust_bus_name)
		AudioServer.set_bus_send(fx_idx, "Master")

		_fx_reverb = AudioEffectReverb.new()
		_fx_reverb.room_size = 0.38
		_fx_reverb.damping = 0.58
		_fx_reverb.predelay_msec = 26.0
		_fx_reverb.spread = 1.0
		_fx_reverb.wet = 0.10
		_fx_reverb.dry = 0.96
		AudioServer.add_bus_effect(fx_idx, _fx_reverb)

		var fx_comp := AudioEffectCompressor.new()
		fx_comp.threshold = -7.0
		fx_comp.ratio = 3.5
		fx_comp.attack_us = 600.0
		fx_comp.release_ms = 85.0
		AudioServer.add_bus_effect(fx_idx, fx_comp)


func _load_looping_wav(path: String) -> AudioStreamWAV:
	var res := load(path)
	if res is AudioStreamWAV:
		var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var frame_count := int(round(wav.get_length() * float(wav.mix_rate)))
		if frame_count <= 0:
			var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch := 2 if wav.stereo else 1
			frame_count = int(wav.data.size() / (bytes_per_sample * ch))
		wav.loop_end = maxi(1, frame_count)
		return wav
	return null


func _load_oneshot_wav(path: String) -> AudioStreamWAV:
	var res := load(path)
	if res is AudioStreamWAV:
		var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return wav
	return null


func _load_engine_and_exhaust_assets() -> void:
	_band_players.clear()
	for p in ENGINE_BAND_PATHS:
		var wav := _load_looping_wav(p)
		if wav == null:
			wav = _gen_v8_fallback_loop()
		_band_players.append(_make_loop_player(wav, _engine_bus_name))

	_f8_band_players.clear()
	for p in F8_BAND_PATHS:
		var fwav := _load_looping_wav(p)
		if fwav == null:
			fwav = _gen_v8_fallback_loop()
		_f8_band_players.append(_make_loop_player(fwav, _engine_bus_name))

	_m4_band_players.clear()
	for p in M4_BAND_PATHS:
		var mwav := _load_looping_wav(p)
		if mwav == null:
			mwav = _gen_v8_fallback_loop()
		_m4_band_players.append(_make_loop_player(mwav, _engine_bus_name))

	_lambo_band_players.clear()
	for p in LAMBO_BAND_PATHS:
		var lwav := _load_looping_wav(p)
		if lwav == null:
			lwav = _gen_v8_fallback_loop()
		_lambo_band_players.append(_make_loop_player(lwav, _engine_bus_name))

	var sub_wav := _load_looping_wav(SUB_EXHAUST_PATH)
	if sub_wav == null:
		sub_wav = _gen_v8_fallback_loop()
	_sub_player = _make_loop_player(sub_wav, _engine_bus_name)

	_shift_soft_stream = _load_oneshot_wav(SHIFT_SOFT_PATH)

	_shift_bang_streams.clear()
	for p in SHIFT_BANG_PATHS:
		var sw := _load_oneshot_wav(p)
		if sw != null:
			_shift_bang_streams.append(sw)

	_crackle_streams.clear()
	for p in CRACKLE_PATHS:
		var cw := _load_oneshot_wav(p)
		if cw != null:
			_crackle_streams.append(cw)

	_flutter_player = AudioStreamPlayer.new()
	_flutter_player.bus = _exhaust_bus_name
	_flutter_player.stream = _load_oneshot_wav(TURBO_FLUTTER_PATH)
	add_child(_flutter_player)

	_crackle_player = AudioStreamPlayer.new()
	_crackle_player.bus = _exhaust_bus_name
	add_child(_crackle_player)


func _make_loop_player(wav: AudioStreamWAV, bus_name: String = "Master") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.bus = bus_name
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


func _get_current_profile() -> Dictionary:
	return CAR_PROFILES.get(GameState.selected_car_id, CAR_PROFILES["ferrari_f8_lbwk"])


func _play_fx_stream(stream: AudioStreamWAV, gain: float, pitch: float) -> void:
	if stream == null or _fx_pool.is_empty():
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	if eng_vol <= 0.01:
		return
	var p := _fx_pool[_fx_pool_idx]
	_fx_pool_idx = (_fx_pool_idx + 1) % _fx_pool.size()
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.55, 1.8)
	p.volume_db = linear_to_db(maxf(0.0001, gain * eng_vol))
	p.play()


func play_ui_tone(freq: float = 740.0, _duration: float = 0.11) -> void:
	if not _ui_player:
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var sfx_vol := float(GameState.settings.get("sfx_volume", 0.85)) * master_vol
	if sfx_vol <= 0.01:
		return
	_ui_player.pitch_scale = clampf(freq / 880.0, 0.25, 2.5)
	_ui_player.volume_db = linear_to_db(0.32 * sfx_vol)
	_ui_player.play()


func play_checkpoint_tone() -> void:
	play_ui_tone(960.0, 0.14)


func play_crash_impact(intensity: float = 1.0) -> void:
	if _crash_stream == null:
		return
	var g := clampf(0.45 + intensity * 0.55, 0.45, 1.05)
	_play_fx_stream(_crash_stream, g, randf_range(0.86, 1.08))


func play_repair_sound() -> void:
	if _repair_stream == null:
		return
	_play_fx_stream(_repair_stream, 0.78, 1.0)


func _trigger_crackle_volley(stream_idx: int, strength: float = 1.0) -> void:
	if _crackle_streams.is_empty() or not _crackle_player:
		return
	var prof := _get_current_profile()
	var base_gain: float = float(prof.get("crackle_gain", 0.45)) * strength
	var base_pitch: float = float(prof.get("crackle_pitch", 1.0)) * randf_range(0.94, 1.07)
	var idx := clampi(stream_idx, 0, _crackle_streams.size() - 1)
	_crackle_player.stream = _crackle_streams[idx]
	_crackle_player.pitch_scale = clampf(base_pitch, 0.65, 1.45)
	_crackle_target_gain = base_gain
	_crackle_fade = 1.0
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	_crackle_player.volume_db = linear_to_db(maxf(0.0001, base_gain * eng_vol))
	_crackle_player.play()


func play_shift_pop(is_downshift: bool = false, nitro_bang: bool = false) -> void:
	var prof := _get_current_profile()
	var c_pitch: float = float(prof.get("crackle_pitch", 1.0))
	last_shift_was_nitro_bang = false

	if nitro_bang:
		# LOUD Backfire / Backshot EXCLUSIVELY when shifting while Nitro is firing!
		last_shift_was_nitro_bang = true
		_shift_cut_timer = 0.068
		if not _shift_bang_streams.is_empty():
			var st := _shift_bang_streams[randi() % _shift_bang_streams.size()]
			_play_fx_stream(st, 0.86, randf_range(0.93, 1.08))
		if target_car and target_car.visual_builder:
			target_car.visual_builder.trigger_exhaust_pop_flame(1.35)
	elif is_downshift:
		# Authentic rolling downshift exhaust crackle/burble cascade (NO gunshot bang!)
		_trigger_crackle_volley(3, 0.95)
	else:
		# Sporty, refined DCT upshift burble/crackle for normal shifts (NO loud backshot!)
		_shift_cut_timer = 0.036
		if _shift_soft_stream != null:
			_play_fx_stream(_shift_soft_stream, 0.36, c_pitch * randf_range(0.94, 1.06))


func on_gear_shifted(new_gear: int) -> void:
	if not target_car:
		return
	var is_down := new_gear < _prev_gear
	_prev_gear = new_gear
	var prof := _get_current_profile()
	if not bool(prof.get("has_shift_pop", true)):
		return
	if target_car.speed_kmh < 28.0:
		return
	if target_car.nitro_active and not is_down:
		play_shift_pop(false, true)
	elif is_down:
		play_shift_pop(true, false)
	elif target_car.throttle_input > 0.25:
		play_shift_pop(false, false)


func _play_turbo_flutter(strength: float) -> void:
	if not _flutter_player or _flutter_player.stream == null or _flutter_cooldown > 0.0:
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	if eng_vol <= 0.01:
		return
	_flutter_cooldown = 0.55
	_flutter_player.pitch_scale = randf_range(0.94, 1.12)
	_flutter_player.volume_db = linear_to_db(maxf(0.0001, 0.34 * strength * eng_vol))
	_flutter_player.play()


func _update_tunnel_reverb(dt: float) -> void:
	var target_wet := 0.06
	var target_room := 0.34
	var target_damp := 0.65

	if target_car:
		# 1. Check exact registered city reverb zones (Neon Tunnel, Parking Garage, Showroom)
		var matched_zone: Dictionary = {}
		if city_builder:
			matched_zone = city_builder.get_reverb_zone_at(target_car.global_position)

		if not matched_zone.is_empty():
			target_wet = float(matched_zone["wet"])
			target_room = float(matched_zone["room_size"])
			target_damp = float(matched_zone["damping"])
		else:
			# 2. Automatic overhead roof raycast fallback (works under ANY canopy/overpass/tunnel!)
			_roof_check_counter = (_roof_check_counter + 1) % 5
			if _roof_check_counter == 0:
				var world3d := target_car.get_world_3d()
				if world3d:
					var space := world3d.direct_space_state
					var from_p := target_car.global_position + Vector3(0.0, 1.4, 0.0)
					var to_p := from_p + Vector3(0.0, 13.5, 0.0)
					var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
					q.exclude = [target_car.get_rid()]
					var hit := space.intersect_ray(q)
					_roof_overhead = not hit.is_empty()
			if _roof_overhead:
				target_wet = 0.46
				target_room = 0.78
				target_damp = 0.30

	var rate := 6.5 if target_wet > current_tunnel_reverb else 3.8
	current_tunnel_reverb = lerpf(current_tunnel_reverb, target_wet, 1.0 - exp(-rate * dt))

	if _engine_reverb:
		_engine_reverb.wet = current_tunnel_reverb
		_engine_reverb.room_size = lerpf(_engine_reverb.room_size, target_room, 1.0 - exp(-5.0 * dt))
		_engine_reverb.damping = lerpf(_engine_reverb.damping, target_damp, 1.0 - exp(-5.0 * dt))
	if _fx_reverb:
		_fx_reverb.wet = clampf(current_tunnel_reverb * 1.05 + 0.05, 0.08, 0.68)
		_fx_reverb.room_size = lerpf(_fx_reverb.room_size, minf(0.92, target_room + 0.04), 1.0 - exp(-5.0 * dt))
		_fx_reverb.damping = lerpf(_fx_reverb.damping, maxf(0.18, target_damp - 0.04), 1.0 - exp(-5.0 * dt))


func _process(delta: float) -> void:
	var dt := maxf(delta, 0.001)
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol * clampf(on_foot_distance_attenuation, 0.18, 1.0)
	var sfx_vol := float(GameState.settings.get("sfx_volume", 0.85)) * master_vol

	if _shift_cut_timer > 0.0:
		_shift_cut_timer = maxf(0.0, _shift_cut_timer - dt)
	if _overrun_cooldown > 0.0:
		_overrun_cooldown = maxf(0.0, _overrun_cooldown - dt)
	if _flutter_cooldown > 0.0:
		_flutter_cooldown = maxf(0.0, _flutter_cooldown - dt)

	_update_tunnel_reverb(dt)

	if target_car:
		var prof := _get_current_profile()
		var pitch_mult: float = float(prof["pitch_mult"])
		var has_turbo: bool = bool(prof["has_turbo"])

		var rpm := target_car.rpm
		var rpm_norm := clampf((rpm - 900.0) / 7600.0, 0.0, 1.08)
		var throttle := target_car.throttle_input
		if target_car.nitro_active:
			throttle = 1.0

		# Throttle lift-off -> authentic rolling exhaust crackle & burble cascade (all 4 cars, individually tuned!)
		if throttle > 0.38:
			_throttle_hold_time = minf(_throttle_hold_time + dt, 3.0)
			if _crackle_player and _crackle_player.playing and throttle > 0.55:
				# Smoothly cut overrun burble the instant player stomps back on the gas!
				_crackle_fade = maxf(0.0, _crackle_fade - dt * 16.0)
				_crackle_player.volume_db = linear_to_db(maxf(0.0001, _crackle_target_gain * _crackle_fade * eng_vol))
				if _crackle_fade <= 0.01:
					_crackle_player.stop()
		else:
			if _prev_throttle > 0.38 and _throttle_hold_time > 0.15 and rpm > 2750.0 and _overrun_cooldown <= 0.0:
				var c_gain := float(prof.get("crackle_gain", 0.0))
				if c_gain > 0.02:
					var rpm_strength := clampf((rpm - 2400.0) / 4800.0, 0.55, 1.15)
					_trigger_crackle_volley(randi() % 3, rpm_strength)
					_overrun_cooldown = 0.55
				if has_turbo and rpm > 4800.0:
					_play_turbo_flutter(clampf((rpm - 4400.0) / 4000.0, 0.4, 1.0))
			_throttle_hold_time = maxf(0.0, _throttle_hold_time - dt * 3.0)

		_prev_throttle = throttle

		var target_load := clampf(throttle * 0.78 + 0.22 + (0.14 if target_car.nitro_active else 0.0), 0.22, 1.12)
		var load_rate := 16.0 if target_load > _smooth_load else 6.5
		_smooth_load = lerpf(_smooth_load, target_load, 1.0 - exp(-load_rate * dt))

		if _engine_lp:
			var cutoff := lerpf(1750.0, 19000.0, clampf((_smooth_load - 0.22) / 0.85, 0.0, 1.0))
			cutoff = maxf(cutoff, lerpf(1750.0, 8200.0, rpm_norm))
			_engine_lp.cutoff_hz = cutoff
		if _engine_drive:
			var max_drv: float = float(prof["drive_max"])
			_engine_drive.drive = lerpf(0.05, max_drv, clampf(_smooth_load * (0.45 + 0.55 * rpm_norm), 0.0, 1.0))

		var target_shift_cut := 0.36 if _shift_cut_timer > 0.0 else 1.0
		_smooth_shift_cut = lerpf(_smooth_shift_cut, target_shift_cut, 1.0 - exp(-42.0 * dt))
		var shift_cut := _smooth_shift_cut

		# 1. Exact-RPM phase-locked dedicated sound banks (Ferrari F8 Flat-Plane V8 / BMW M4 S55/S58 Inline-6!)
		var bank_id: String = str(prof.get("bank", "mech"))
		var bank_mix: float = float(prof.get("bank_mix", 0.0))
		var mech_mix: float = float(prof.get("mech_mix", 1.0))
		var bank_pm: float = float(prof.get("bank_pitch_mult", 1.0))

		_update_rpm_locked_bank(_f8_band_players, F8_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "f8" else 0.0, _smooth_load * shift_cut * eng_vol)
		_update_rpm_locked_bank(_m4_band_players, M4_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "m4" else 0.0, _smooth_load * shift_cut * eng_vol)
		_update_rpm_locked_bank(_lambo_band_players, LAMBO_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "lambo" else 0.0, _smooth_load * shift_cut * eng_vol)

		# 2. Equal-power 6-band real recorded multi-RPM engine crossfade (primary for GT-R, mechanical layer for F8 & M4!)
		var band_count := _band_players.size()
		var scaled_pos := clampf(rpm_norm, 0.0, 1.0) * float(band_count - 1)
		for i in range(band_count):
			var dist := absf(scaled_pos - float(i))
			var weight := 0.0
			if dist < 1.15:
				weight = cos((dist / 1.15) * PI * 0.5)
				weight = weight * weight
			var band_center := float(i) / float(maxi(1, band_count - 1))
			var rel_pitch := pow(2.0, (rpm_norm - band_center) * 1.45) * lerpf(0.84, 1.16, band_center) * pitch_mult
			_band_players[i].pitch_scale = clampf(rel_pitch, 0.45, 2.45)
			var band_gain := weight * mech_mix * (0.58 * _smooth_load) * shift_cut * eng_vol
			_band_players[i].volume_db = linear_to_db(maxf(0.0001, band_gain))

		# Deep exhaust sub-growl layer
		var sub_g: float = float(prof["sub_gain"]) * _smooth_load * lerpf(1.02, 0.62, rpm_norm) * shift_cut * eng_vol
		_sub_player.pitch_scale = clampf(lerpf(0.68, 2.35, rpm_norm) * pitch_mult * 0.95, 0.45, 2.8)
		_sub_player.volume_db = linear_to_db(maxf(0.0001, sub_g))

		# Twin-turbo spool whine
		var turbo_base: float = float(prof["turbo_gain"])
		var boost := clampf((rpm - 2800.0) / 5400.0, 0.0, 1.0) * throttle
		var turbo_gain := boost * turbo_base * eng_vol * (1.35 if target_car.nitro_active else 1.0)
		_turbo_player.pitch_scale = lerpf(0.75, 2.45, clampf(rpm_norm * 0.8 + throttle * 0.25, 0.0, 1.15))
		_turbo_player.volume_db = linear_to_db(maxf(0.0001, turbo_gain))

		# Tire screech on drift/slip
		var slip := target_car.slip_intensity if target_car.speed_kmh > 20.0 else 0.0
		var screech_gain := clampf((slip - 0.18) * 0.38, 0.0, 0.28) * sfx_vol
		_screech_player.pitch_scale = lerpf(0.84, 1.28, slip)
		_screech_player.volume_db = linear_to_db(maxf(0.0001, screech_gain))

		# Nitro jet roar
		var nitro_gain := (0.34 * sfx_vol) if target_car.nitro_active else 0.0001
		_nitro_player.pitch_scale = 1.0 + rpm_norm * 0.40
		_nitro_player.volume_db = linear_to_db(maxf(0.0001, nitro_gain))
	else:
		for bp in _band_players:
			bp.volume_db = -80.0
		for fp in _f8_band_players:
			fp.volume_db = -80.0
		for mp in _m4_band_players:
			mp.volume_db = -80.0
		for lp in _lambo_band_players:
			lp.volume_db = -80.0
		if _sub_player:
			_sub_player.volume_db = -80.0
		_turbo_player.volume_db = -80.0
		_screech_player.volume_db = -80.0
		_nitro_player.volume_db = -80.0

	var siren_gain := clampf(police_siren_intensity * 0.24 * sfx_vol, 0.0001, 0.30)
	_siren_player.volume_db = linear_to_db(siren_gain)


func _update_rpm_locked_bank(
	players: Array[AudioStreamPlayer],
	band_rpms: Array[float],
	rpm: float,
	pitch_mult: float,
	mix: float,
	gain_scale: float
) -> void:
	if mix <= 0.001 or players.is_empty():
		for p in players:
			p.volume_db = -80.0
		return
	var rpm_clamped := clampf(rpm, 900.0, 8900.0)
	var cnt := players.size()
	for i in range(cnt):
		var center_rpm: float = band_rpms[i]
		var prev_rpm: float = band_rpms[i - 1] if i > 0 else 650.0
		var next_rpm: float = band_rpms[i + 1] if i < cnt - 1 else 9600.0
		var w := 0.0
		if rpm_clamped >= prev_rpm and rpm_clamped <= center_rpm:
			var u := (rpm_clamped - prev_rpm) / maxf(1.0, center_rpm - prev_rpm)
			w = sin(u * PI * 0.5)
		elif rpm_clamped > center_rpm and rpm_clamped <= next_rpm:
			var u := (next_rpm - rpm_clamped) / maxf(1.0, next_rpm - center_rpm)
			w = sin(u * PI * 0.5)
		elif i == 0 and rpm_clamped < prev_rpm:
			w = 1.0
		elif i == cnt - 1 and rpm_clamped > next_rpm:
			w = 1.0
		players[i].pitch_scale = clampf((rpm_clamped / center_rpm) * pitch_mult, 0.50, 2.25)
		var presence := lerpf(0.78, 1.24, clampf((rpm_clamped - 2400.0) / 5600.0, 0.0, 1.0))
		var g := w * mix * 0.62 * presence * gain_scale
		players[i].volume_db = linear_to_db(maxf(0.0001, g))


func _pack_pcm16_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _gen_v8_fallback_loop() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.5)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var base_hz := 90.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var s := sin(TAU * base_hz * t) * 0.45 + sin(TAU * (base_hz * 2.0) * t) * 0.32 + sin(TAU * (base_hz * 3.0) * t) * 0.22 + sin(TAU * (base_hz * 0.5) * t) * 0.35
		buf[i] = tanh(s * 1.9) * 0.72
	return _pack_pcm16_wav(buf, true)


func _gen_turbo_whine_loop() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.4)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var c1 := roundf(1180.0 * 0.4)
	var c2 := roundf(2360.0 * 0.4)
	var c3 := roundf(3540.0 * 0.4)
	for i in range(count):
		var u := float(i) / float(count)
		# Pure integer-harmonic phase-locked whistle -> 100% click-free seamless loop!
		var whistle := sin(TAU * c1 * u) * 0.52 + sin(TAU * c2 * u) * 0.22 + sin(TAU * c3 * u) * 0.08
		buf[i] = clampf(whistle * 0.38, -0.85, 0.85)
	return _pack_pcm16_wav(buf, true)


func _gen_screech_loop() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.4)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var w := randf_range(-1.0, 1.0)
		lp = lerpf(lp, w, 0.2)
		var tone := sin(TAU * 860.0 * t) * 0.5 + sin(TAU * 1240.0 * t) * 0.25
		buf[i] = clampf(tone * 0.55 + (w - lp) * 0.45, -0.9, 0.9) * 0.65
	return _pack_pcm16_wav(buf, true)


func _gen_nitro_loop() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.5)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.12)
		buf[i] = clampf(lp * 0.85 + sin(TAU * 160.0 * t) * 0.35, -0.9, 0.9) * 0.75
	return _pack_pcm16_wav(buf, true)


func _gen_siren_loop() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 1.4)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var hz := lerpf(620.0, 1220.0, 0.5 - 0.5 * cos(TAU * u))
		phase += hz / float(SAMPLE_RATE)
		buf[i] = sin(TAU * phase) * 0.62
	return _pack_pcm16_wav(buf, true)


func _gen_ui_blip(freq: float, dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var env := 1.0 - float(i) / float(count)
		var t := float(i) / float(SAMPLE_RATE)
		buf[i] = sin(TAU * freq * t) * env * 0.7
	return _pack_pcm16_wav(buf, false)


func _gen_crash_impact_wav() -> AudioStreamWAV:
	# Deep chassis thud + metallic sheet-metal crunch + brief gravel/glass scatter
	var count := int(SAMPLE_RATE * 0.46)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var thud_env := exp(-t * 16.0)
		var crunch_env := exp(-t * 8.5)
		var thud := sin(TAU * lerpf(135.0, 42.0, minf(1.0, t * 8.0)) * t) * thud_env * 0.85
		var w := randf_range(-1.0, 1.0)
		lp = lerpf(lp, w, 0.28)
		var metal := (sin(TAU * 312.0 * t) * 0.4 + sin(TAU * 740.0 * t) * 0.3 + (w - lp) * 0.9) * crunch_env * 0.55
		buf[i] = tanh((thud + metal) * 1.4) * 0.88
	return _pack_pcm16_wav(buf, false)


func _gen_repair_wrench_wav() -> AudioStreamWAV:
	# Crisp twin pneumatic impact-wrench bursts followed by a bright emerald completion chime
	var count := int(SAMPLE_RATE * 0.78)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var s := 0.0
		if t < 0.34:
			var burst := 1.0 if (t < 0.14 or (t > 0.19 and t < 0.33)) else 0.0
			var buzz := sin(TAU * 680.0 * t) * 0.35 + sin(TAU * 1360.0 * t) * 0.22 + randf_range(-0.35, 0.35)
			var rattle := 0.5 + 0.5 * sin(TAU * 42.0 * t)
			s = buzz * rattle * burst * 0.45
		elif t >= 0.36:
			var ct := t - 0.36
			var env := exp(-ct * 6.5)
			var c1 := sin(TAU * 659.25 * ct) * 0.42 # E5
			var c2 := sin(TAU * 880.0 * ct) * 0.36  # A5
			var c3 := sin(TAU * 1318.5 * ct) * 0.28 # E6
			s = (c1 + c2 + c3) * env * 0.55
		buf[i] = clampf(s, -0.92, 0.92)
	return _pack_pcm16_wav(buf, false)


func play_thunder(intensity: float = 0.85) -> void:
	if not _thunder_player or not _thunder_stream:
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var sfx_vol := float(GameState.settings.get("sfx_volume", 0.85)) * master_vol
	if sfx_vol <= 0.01:
		return
	_thunder_player.pitch_scale = randf_range(0.84, 1.12)
	_thunder_player.volume_db = linear_to_db(maxf(0.0001, clampf(intensity, 0.35, 1.0) * 0.55 * sfx_vol))
	_thunder_player.play()


func _gen_thunder_wav() -> AudioStreamWAV:
	# Deep cinematic storm thunder crack + rolling alpine valley sub-bass rumble
	var count := int(SAMPLE_RATE * 2.4)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var w := randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, 0.045)
		lp2 = lerpf(lp2, lp1, 0.035)
		var crack := w * exp(-t * 11.0) * 0.55
		var rumble_env := smoothstep(0.0, 0.16, t) * exp(-t * 1.15) * (0.72 + 0.28 * sin(TAU * 2.7 * t))
		var sub := sin(TAU * lerpf(58.0, 32.0, minf(1.0, t * 0.5)) * t) * 0.45 + lp2 * 2.4
		buf[i] = tanh((crack + sub * rumble_env) * 1.25) * 0.88
	return _pack_pcm16_wav(buf, false)
