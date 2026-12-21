class_name CarAudio
extends Node
## Studio-grade multi-band supercar audio engine for Moonlight Society.
## - 6 real recorded CC0 multi-RPM engine loops (loop_0..loop_5.wav) + sub-exhaust rumble
## - Per-car acoustic profiles (Ferrari F8 V8, BMW M4 S58, Aventador V12)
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
## Valhalla-Bank aus der Nutzer-Aufnahme valhalla_sound.mov (Original-Pitch, daher
## sind die Band-RPMs proportional zu den echten Grundfrequenzen der Schnitte).
## Die sechs Loops wurden beim Schnitt pitch-stabilisiert (die Aufnahme beschleunigt
## innerhalb der Take-Fenster), damit beim Hochdrehen kein periodisches Jaulen entsteht.
const VALHALLA_BAND_PATHS: Array[String] = [
	"res://assets/audio/engine/valhalla_loop_0.wav",
	"res://assets/audio/engine/valhalla_loop_1.wav",
	"res://assets/audio/engine/valhalla_loop_2.wav",
	"res://assets/audio/engine/valhalla_loop_3.wav",
	"res://assets/audio/engine/valhalla_loop_4.wav",
	"res://assets/audio/engine/valhalla_loop_5.wav",
]
const VALHALLA_BAND_RPMS: Array[float] = [813.0, 1356.0, 2205.0, 3316.0, 5899.0, 8300.0]
const VALHALLA_BANG_PATHS: Array[String] = [
	"res://assets/audio/engine/valhalla_bang_1.wav",
	"res://assets/audio/engine/valhalla_bang_2.wav",
]
## Neue, eigene M4/S58-Pops (knackiger, rassiger Inline-6-Bang statt der alten Shift-Bangs).
const BMW_BANG_PATHS: Array[String] = [
	"res://assets/audio/engine/bmw_bang_1.wav",
	"res://assets/audio/engine/bmw_bang_2.wav",
	"res://assets/audio/engine/bmw_bang_3.wav",
]
const SUB_EXHAUST_PATH := "res://assets/audio/engine/sub_exhaust_loop.wav"
const SHIFT_SOFT_PATH := "res://assets/audio/engine/shift_crackle_soft.wav"
const SHIFT_BANG_PATHS: Array[String] = [
	"res://assets/audio/engine/shift_bang_1.wav",
	"res://assets/audio/engine/shift_bang_2.wav",
	"res://assets/audio/engine/shift_bang_3.wav",
]
## Echter Lift-off-Burble: kurze, weiche Pops aus dem Video-Anfang, nahtlos geloopt.
const BURBLE_SOFT_PATH := "res://assets/audio/engine/burble_soft_loop.wav"
## Kurzer, aus dem Burble geschnittener DSG-Bark fuer Volllast-Upshifts.
const DSG_SHIFT_BARK_PATH := "res://assets/audio/engine/dsg_shift_bark.wav"
const TURBO_FLUTTER_PATH := "res://assets/audio/engine/turbo_flutter.wav"

# Echte Reifengeraeusche (Olenchic / Nissan Maxima Handbrake) + zugeschnittene Crash-Pieces
const TIRE_SQUEAL_LOOP_PATH := "res://assets/audio/tires/tire_squeal_loop.wav"
const HANDBRAKE_LOOP_PATH := "res://assets/audio/tires/handbrake_lock_loop.wav"
const CRASH_PIECE_PATHS: Array[String] = [
	"res://assets/audio/crash/crash_piece_1.wav",
	"res://assets/audio/crash/crash_piece_2.wav",
	"res://assets/audio/crash/crash_piece_3.wav",
	"res://assets/audio/crash/crash_piece_4.wav",
	"res://assets/audio/crash/crash_piece_5.wav",
	"res://assets/audio/crash/crash_piece_6.wav",
	"res://assets/audio/crash/crash_piece_7.wav",
	"res://assets/audio/crash/crash_piece_8.wav",
]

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
		"bank": "valhalla",        # Gleicher Motorsound wie der Valhalla (valhalla_sound.mov)
		"bank_pitch_mult": 0.95,
		"bank_mix": 0.86,
		"mech_mix": 0.16,
		"pitch_mult": 0.96,
		"sub_gain": 0.24,
		"turbo_gain": 0.14,
		"has_turbo": true,
		"crackle_gain": 0.58,
		"crackle_pitch": 1.0,
		"drive_max": 0.17,
		"bang_bank": "valhalla",
	},
	"bmw_m4_redeyes": {
		"bank": "m4",
		"bank_pitch_mult": 0.90, # Deep raspy German S55/S58 Inline-6 snarl!
		"bank_mix": 0.84,   # S58-Reihensechszylinder klar statt matschiger Mehrfach-Layer
		"mech_mix": 0.20,
		"pitch_mult": 0.92,
		"sub_gain": 0.30,
		"turbo_gain": 0.15,
		"has_turbo": true,
		"crackle_gain": 0.64,
		"crackle_pitch": 0.94, # Real recorded exhaust crackle (deeper German M Sport+ tone)
		"drive_max": 0.18,
		"bang_bank": "valhalla",   # Gleiche Pops wie der Ferrari/Valhalla, nur leiser
		"bang_gain_mult": 0.78,
	},
	"aston_martin_valhalla": {
		"bank": "valhalla",        # Eigene Aufnahme aus valhalla_sound.mov (6 RPM-Baender + Pop/Bang)
		"bank_pitch_mult": 0.95,
		"bank_mix": 0.86,
		"mech_mix": 0.16,
		"pitch_mult": 0.96,
		"sub_gain": 0.24,
		"turbo_gain": 0.14,
		"has_turbo": true,
		"crackle_gain": 0.58,
		"crackle_pitch": 1.0,
		"drive_max": 0.17,
		"bang_bank": "valhalla",
	},
	"lamborghini_aventador": {
		"bank": "lambo",
		"bank_pitch_mult": 0.94, # Dedicated thunderous singing Lamborghini exotic roar!
		"bank_mix": 0.88,   # V12-Singnote sauber, nur noch wenig Generic-Beimischung
		"mech_mix": 0.16,
		"pitch_mult": 1.02,
		"sub_gain": 0.28,
		"turbo_gain": 0.0,
		"has_turbo": false,
		"crackle_gain": 0.68,
		"crackle_pitch": 1.05, # Real recorded exhaust crackle (signature Lambo crisp burst!)
		"drive_max": 0.18,
	},
}

var _band_players: Array[AudioStreamPlayer] = []
var _f8_band_players: Array[AudioStreamPlayer] = []
var _m4_band_players: Array[AudioStreamPlayer] = []
var _lambo_band_players: Array[AudioStreamPlayer] = []
var _valhalla_band_players: Array[AudioStreamPlayer] = []
var _sub_player: AudioStreamPlayer
var _turbo_player: AudioStreamPlayer
var _screech_player: AudioStreamPlayer
var _handbrake_player: AudioStreamPlayer
var _nitro_player: AudioStreamPlayer
var _siren_player: AudioStreamPlayer
var _rain_amb_player: AudioStreamPlayer
var _prev_grounded: int = 4
var _thump_stream: AudioStreamWAV
var _flutter_player: AudioStreamPlayer
var _shift_bark_player: AudioStreamPlayer
var _burble_soft_player: AudioStreamPlayer
var _burble_soft_gain: float = 0.0
var _lift_time: float = 0.0

var _ui_player: AudioStreamPlayer
var _fx_pool: Array[AudioStreamPlayer] = []
var _fx_pool_idx: int = 0

var _shift_soft_stream: AudioStreamWAV
var _shift_bark_stream: AudioStreamWAV
var _shift_bang_streams: Array[AudioStreamWAV] = []
var _valhalla_bang_streams: Array[AudioStreamWAV] = []
var _bmw_bang_streams: Array[AudioStreamWAV] = []

var _blip_stream: AudioStreamWAV
var _crash_light_stream: AudioStreamWAV
var _crash_medium_stream: AudioStreamWAV
var _crash_heavy_stream: AudioStreamWAV
var _crash_piece_streams: Array[AudioStreamWAV] = []
var _crash_piece_samples: Array[PackedFloat32Array] = []
var _crash_cooldown: float = 0.0
var _hb_gain_smooth: float = 0.0
var _squeal_gain_smooth: float = 0.0
var _repair_stream: AudioStreamWAV
var _thunder_stream: AudioStream       # Haupt-Blitz
var _thunder_small_stream: AudioStream # kleiner Blitz
var _thunder_player: AudioStreamPlayer

# Live DSP Bus effects
var _engine_bus_name: String = "EngineBus"
var _exhaust_bus_name: String = "ExhaustFXBus"
var _engine_bus_idx: int = -1
var _exhaust_bus_idx: int = -1
var _engine_lp: AudioEffectLowPassFilter
var _engine_drive: AudioEffectDistortion
var _engine_reverb: AudioEffectReverb
var _engine_comp: AudioEffectCompressor
var _fx_reverb: AudioEffectReverb
var _fx_delay: AudioEffectDelay
var _fx_comp: AudioEffectCompressor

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
var current_tunnel_factor: float = 0.0
var last_shift_was_nitro_bang: bool = false


func _ready() -> void:
	_setup_audio_buses()
	_load_engine_and_exhaust_assets()

	# Keep transient loop players STOPPED until actually active (ZERO background noise floor!)
	_turbo_player = _make_loop_player(_gen_turbo_whine_loop(), _engine_bus_name, false)
	# Echte Aufnahme (Olenchic) als Reifenquietschen, synthetischer Fallback nur bei fehlender Datei.
	var squeal_wav := _load_looping_wav(TIRE_SQUEAL_LOOP_PATH)
	if squeal_wav == null:
		squeal_wav = _gen_screech_loop()
	_screech_player = _make_loop_player(squeal_wav, "Master", false)
	# Nissan Maxima Handbremse: blockierende Reifen / gebremster Slide.
	var hb_wav := _load_looping_wav(HANDBRAKE_LOOP_PATH)
	if hb_wav == null:
		hb_wav = _gen_screech_loop()
	_handbrake_player = _make_loop_player(hb_wav, "Master", false)
	_nitro_player = _make_loop_player(_gen_nitro_loop(), _exhaust_bus_name, false)
	_load_crash_pieces()
	_siren_player = _make_loop_player(_gen_siren_loop(), "Master", false)

	_blip_stream = _gen_ui_blip(880.0, 0.12)
	_crash_light_stream = _gen_crash_tier_wav(0)
	_crash_medium_stream = _gen_crash_tier_wav(1)
	_crash_heavy_stream = _gen_crash_tier_wav(2)
	_repair_stream = _gen_repair_wrench_wav()
	# Echter Donner der Haupt-Blitze (MP3), Fallback auf das prozedurale WAV.
	_thunder_stream = load("res://assets/audio/weather/thunder_main.mp3") as AudioStream
	_thunder_small_stream = load("res://assets/audio/weather/thunder_small.mp3") as AudioStream
	if _thunder_stream == null:
		_thunder_stream = _gen_thunder_wav()
	if _thunder_small_stream == null:
		_thunder_small_stream = _thunder_stream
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
		_engine_lp.resonance = 0.54
		AudioServer.add_bus_effect(eng_idx, _engine_lp)

		_engine_drive = AudioEffectDistortion.new()
		_engine_drive.mode = AudioEffectDistortion.MODE_OVERDRIVE
		_engine_drive.drive = 0.08
		_engine_drive.post_gain = 0.0
		AudioServer.add_bus_effect(eng_idx, _engine_drive)

		_engine_reverb = AudioEffectReverb.new()
		_engine_reverb.room_size = 0.30
		_engine_reverb.damping = 0.68
		_engine_reverb.predelay_msec = 26.0
		_engine_reverb.hipass = 0.08
		_engine_reverb.spread = 1.0
		_engine_reverb.wet = 0.04
		_engine_reverb.dry = 1.0
		AudioServer.add_bus_effect(eng_idx, _engine_reverb)

		_engine_comp = AudioEffectCompressor.new()
		_engine_comp.threshold = -3.5
		_engine_comp.ratio = 2.2
		_engine_comp.attack_us = 2500.0
		_engine_comp.release_ms = 110.0
		AudioServer.add_bus_effect(eng_idx, _engine_comp)
	_engine_bus_idx = eng_idx

	var fx_idx := AudioServer.get_bus_index(_exhaust_bus_name)
	if fx_idx == -1:
		AudioServer.add_bus()
		fx_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(fx_idx, _exhaust_bus_name)
		AudioServer.set_bus_send(fx_idx, "Master")

		_fx_reverb = AudioEffectReverb.new()
		_fx_reverb.room_size = 0.34
		_fx_reverb.damping = 0.60
		_fx_reverb.predelay_msec = 28.0
		_fx_reverb.hipass = 0.08
		_fx_reverb.spread = 1.0
		_fx_reverb.wet = 0.06
		_fx_reverb.dry = 1.0
		AudioServer.add_bus_effect(fx_idx, _fx_reverb)

		# Tunnel-Slapback fuer Pops/Backfires: aussen komplett aus, im Tunnel
		# schiebt er dem Knall ein fettes, kurzes Echo hinterher.
		_fx_delay = AudioEffectDelay.new()
		_fx_delay.dry = 1.0
		_fx_delay.tap1_active = false
		_fx_delay.tap1_delay_ms = 92.0
		_fx_delay.tap1_level_db = -60.0
		_fx_delay.tap1_pan = -0.25
		_fx_delay.tap2_active = false
		_fx_delay.tap2_delay_ms = 164.0
		_fx_delay.tap2_level_db = -60.0
		_fx_delay.tap2_pan = 0.25
		_fx_delay.feedback_active = false
		_fx_delay.feedback_delay_ms = 186.0
		_fx_delay.feedback_level_db = -60.0
		_fx_delay.feedback_lowpass = 2600.0
		AudioServer.add_bus_effect(fx_idx, _fx_delay)

		_fx_comp = AudioEffectCompressor.new()
		_fx_comp.threshold = -2.5
		_fx_comp.ratio = 2.4
		_fx_comp.attack_us = 1200.0
		_fx_comp.release_ms = 95.0
		AudioServer.add_bus_effect(fx_idx, _fx_comp)
	_exhaust_bus_idx = fx_idx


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
		_band_players.append(_make_loop_player(wav, _engine_bus_name, false))

	_f8_band_players.clear()
	for p in F8_BAND_PATHS:
		var fwav := _load_looping_wav(p)
		if fwav == null:
			fwav = _gen_v8_fallback_loop()
		_f8_band_players.append(_make_loop_player(fwav, _engine_bus_name, false))

	_m4_band_players.clear()
	for p in M4_BAND_PATHS:
		var mwav := _load_looping_wav(p)
		if mwav == null:
			mwav = _gen_v8_fallback_loop()
		_m4_band_players.append(_make_loop_player(mwav, _engine_bus_name, false))

	_lambo_band_players.clear()
	for p in LAMBO_BAND_PATHS:
		var lwav := _load_looping_wav(p)
		if lwav == null:
			lwav = _gen_v8_fallback_loop()
		_lambo_band_players.append(_make_loop_player(lwav, _engine_bus_name, false))

	_valhalla_band_players.clear()
	for p in VALHALLA_BAND_PATHS:
		var vwav := _load_looping_wav(p)
		if vwav == null:
			vwav = _gen_v8_fallback_loop()
		_valhalla_band_players.append(_make_loop_player(vwav, _engine_bus_name, false))

	var sub_wav := _load_looping_wav(SUB_EXHAUST_PATH)
	if sub_wav == null:
		sub_wav = _gen_v8_fallback_loop()
	_sub_player = _make_loop_player(sub_wav, _engine_bus_name, false)

	_shift_soft_stream = _load_oneshot_wav(SHIFT_SOFT_PATH)
	_shift_bark_stream = _load_oneshot_wav(DSG_SHIFT_BARK_PATH)

	_shift_bang_streams.clear()
	for p in SHIFT_BANG_PATHS:
		var sw := _load_oneshot_wav(p)
		if sw != null:
			_shift_bang_streams.append(sw)

	_valhalla_bang_streams.clear()
	for p in VALHALLA_BANG_PATHS:
		var vbw := _load_oneshot_wav(p)
		if vbw != null:
			_valhalla_bang_streams.append(vbw)

	_bmw_bang_streams.clear()
	for p in BMW_BANG_PATHS:
		var bbw := _load_oneshot_wav(p)
		if bbw != null:
			_bmw_bang_streams.append(bbw)

	_flutter_player = AudioStreamPlayer.new()
	_flutter_player.bus = _exhaust_bus_name
	_flutter_player.stream = _load_oneshot_wav(TURBO_FLUTTER_PATH)
	add_child(_flutter_player)

	_shift_bark_player = AudioStreamPlayer.new()
	_shift_bark_player.bus = _exhaust_bus_name
	add_child(_shift_bark_player)

	# Kurzer weicher Burble (startet gestoppt, wird nur beim Gaswegnehmen eingeblendet).
	var soft_wav := _load_looping_wav(BURBLE_SOFT_PATH)
	if soft_wav == null:
		soft_wav = _gen_burble_fallback_loop()
	_burble_soft_player = _make_loop_player(soft_wav, _exhaust_bus_name, false)

	# Zero-noise discrete raindrop patter (stays STOPPED when dry! ZERO road/wind noise loops!)
	_rain_amb_player = _make_loop_player(_gen_soft_rain_patter_loop(2.4), "Master", false)
	_thump_stream = _gen_suspension_thump()


func _load_crash_pieces() -> void:
	_crash_piece_streams.clear()
	_crash_piece_samples.clear()
	for p in CRASH_PIECE_PATHS:
		var wav := _load_oneshot_wav(p)
		if wav != null:
			_crash_piece_streams.append(wav)
			_crash_piece_samples.append(_wav_samples(wav))


func _make_loop_player(wav: AudioStreamWAV, bus_name: String = "Master", auto_start: bool = true) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.bus = bus_name
	p.volume_db = -80.0
	add_child(p)
	if auto_start:
		p.play()
	return p


func _set_loop_active(p: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if p == null:
		return
	if gain > 0.0008:
		p.pitch_scale = pitch
		p.volume_db = linear_to_db(gain)
		if not p.playing:
			p.play()
	else:
		if p.playing:
			p.stop()
		p.volume_db = -80.0


func _get_current_profile() -> Dictionary:
	var pid: String = GameState.selected_car_id
	match pid:
		"huracan_falcon":
			pid = "lamborghini_aventador"
		"urus_absolut", "brabus_g700":
			pid = "ferrari_f8_lbwk"
		"subaru_wrx_sti":
			pid = "bmw_m4_redeyes"
	return CAR_PROFILES.get(pid, CAR_PROFILES["ferrari_f8_lbwk"])


func _play_fx_stream(stream: AudioStreamWAV, gain: float, pitch: float, is_bang: bool = false) -> void:
	if stream == null or _fx_pool.is_empty():
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	if eng_vol <= 0.01:
		return
	# Pops/Backfires knallen im Tunnel deutlich fetter: mehr Pegel, etwas
	# tieferer Druck und ein zusaetzliches Slapback-Echo ueber den Exhaust-Bus.
	if is_bang:
		var tf := clampf(current_tunnel_factor, 0.0, 1.0)
		gain *= 1.0 + tf * 0.85
		pitch *= 1.0 - tf * 0.05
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


## Der lange Crash-Record wird nicht als Ganzes abgespielt: je nach Aufprallstaerke
## und Beruehrungsdauer werden mehrere zugeschnittene Impact-Pieces ueberlagert.
func play_crash_impact(intensity: float = 1.0, contact_duration: float = 0.0) -> void:
	if _crash_cooldown > 0.0:
		return
	var sev := clampf(intensity, 0.12, 1.30)
	var dur := clampf(contact_duration, 0.0, 5.0)
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	if eng_vol <= 0.01:
		return

	_crash_cooldown = 0.18 if dur > 0.4 else 0.12
	var strm: AudioStreamWAV
	var g := 0.62
	if _crash_piece_streams.size() >= 8:
		strm = _compose_crash(sev, dur)
		g = clampf(lerpf(0.52, 0.92, sev), 0.45, 0.95)
	else:
		# Fallback: prozedurale Drei-Stufen-Impakte, falls die MP3-Schnitte fehlen.
		if sev < 0.45:
			strm = _crash_light_stream
			g = lerpf(0.32, 0.56, sev / 0.45)
		elif sev < 0.78:
			strm = _crash_medium_stream
			g = lerpf(0.54, 0.78, (sev - 0.45) / 0.33)
		else:
			strm = _crash_heavy_stream
			g = lerpf(0.74, 0.94, clampf((sev - 0.78) / 0.42, 0.0, 1.0))
	if strm != null:
		_play_fx_stream(strm, g, randf_range(0.94, 1.05))


func _compose_crash(sev: float, dur: float) -> AudioStreamWAV:
	# [Piece-Index, Offset in Sekunden, Gain]
	var plan: Array = []
	plan.append([0, 0.0, lerpf(0.45, 1.0, clampf(sev / 0.95, 0.0, 1.0))])
	if sev > 0.42:
		plan.append([1, 0.45, 0.34 * sev])
		plan.append([3, 0.96, 0.58 * sev])
	if sev > 0.72:
		plan.append([4, 1.55, 0.86 * sev])
		plan.append([5, 2.25, 0.62 * sev])
	# Laengerer Wandkontakt / Schleifen -> mahlende Metalldebris-Pieces + Ausklang.
	var grind := clampi(int(dur / 0.85), 0, 3)
	for i in range(grind):
		plan.append([6, 0.35 + float(i) * 1.35, 0.34 + 0.12 * sev])
	if dur > 0.3 or sev > 0.72:
		plan.append([7, 0.50 + float(grind) * 1.35, 0.26 + 0.30 * sev])

	var total := 0.0
	for entry in plan:
		var idx: int = int(entry[0])
		var off: float = float(entry[1])
		total = maxf(total, off + float(_crash_piece_streams[idx].get_length()))
	total = clampf(total, 0.35, 5.6)
	var count := int(total * float(SAMPLE_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)

	for entry in plan:
		var idx: int = int(entry[0])
		var off: float = float(entry[1])
		var gain: float = float(entry[2])
		if idx >= _crash_piece_samples.size():
			continue
		var s := _crash_piece_samples[idx]
		var start := int(off * float(SAMPLE_RATE))
		var n := mini(s.size(), count - start)
		if n <= 0:
			continue
		for i in range(n):
			buf[start + i] += s[i] * gain

	var fade_in := mini(int(0.004 * float(SAMPLE_RATE)), count)
	var fade_out := mini(int(0.045 * float(SAMPLE_RATE)), count)
	for i in range(count):
		var v := buf[i]
		buf[i] = clampf(v / (1.0 + absf(v) * 0.28), -0.96, 0.96)
		if i < fade_in:
			buf[i] *= float(i) / float(fade_in)
		if i >= count - fade_out:
			buf[i] *= float(count - i) / float(fade_out)
	var wav := _pack_pcm16_wav(buf, false)
	return wav


func _wav_samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	var d := wav.data
	var n := d.size() / 2
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var v := int(d[i * 2]) | (int(d[i * 2 + 1]) << 8)
		if v >= 32768:
			v -= 65536
		out[i] = float(v) / 32768.0
	return out


func play_repair_sound() -> void:
	if _repair_stream == null:
		return
	_play_fx_stream(_repair_stream, 0.78, 1.0)


func _get_active_bang_streams(prof: Dictionary) -> Array[AudioStreamWAV]:
	if str(prof.get("bang_bank", "")) == "valhalla" and not _valhalla_bang_streams.is_empty():
		return _valhalla_bang_streams
	if str(prof.get("bang_bank", "")) == "bmw" and not _bmw_bang_streams.is_empty():
		return _bmw_bang_streams
	return _shift_bang_streams


func _is_valhalla_bang_profile(prof: Dictionary) -> bool:
	return str(prof.get("bang_bank", "")) == "valhalla" and not _valhalla_bang_streams.is_empty()


func _is_fully_tuned_selected_car() -> bool:
	var cfg := GameState.get_current_car_config()
	return int(cfg.get("engine_level", 1)) >= 4 and int(cfg.get("turbo_level", 1)) >= 4


func play_shift_pop(is_downshift: bool = false, nitro_bang: bool = false) -> void:
	var prof := _get_current_profile()
	var c_pitch: float = float(prof.get("crackle_pitch", 1.0))
	last_shift_was_nitro_bang = false

	if nitro_bang:
		# LOUD Backfire / Backshot EXCLUSIVELY when shifting while Nitro is firing!
		last_shift_was_nitro_bang = true
		_shift_cut_timer = 0.068
		var bang_streams := _get_active_bang_streams(prof)
		if not bang_streams.is_empty():
			var st := bang_streams[randi() % bang_streams.size()]
			var bang_mult := float(prof.get("bang_gain_mult", 1.0))
			_play_fx_stream(st, 0.86 * bang_mult, randf_range(0.93, 1.08), true)
		if target_car and target_car.visual_builder:
			target_car.visual_builder.trigger_exhaust_pop_flame(1.35)
	elif not is_downshift:
		# Sporty, refined DCT upshift burble for normal shifts (NO crackle / NO loud backshot!)
		_shift_cut_timer = 0.036
		if _shift_soft_stream != null:
			_play_fx_stream(_shift_soft_stream, 0.36, c_pitch * randf_range(0.94, 1.06))


## Pop/Bang beim Schalten (Hoch- und Runterschalten) aus der jeweiligen Bang-Bank
## (Valhalla-Aufnahme bzw. Shift-Bangs bei voll getunten Autos).
func play_shift_bang(prof: Dictionary, gain: float) -> void:
	var bang_streams := _get_active_bang_streams(prof)
	if bang_streams.is_empty():
		return
	_shift_cut_timer = maxf(_shift_cut_timer, 0.045)
	var st := bang_streams[randi() % bang_streams.size()]
	var bang_mult := float(prof.get("bang_gain_mult", 1.0))
	_play_fx_stream(st, gain * bang_mult, randf_range(0.94, 1.06), true)


## DSG-Bark: derselbe Burble, aber deutlich schneller und kurz — genau der
## „Wuff" beim Durchziehen und Schalten unter Last.
func play_dsg_shift_bark(strength: float = 1.0) -> void:
	if _shift_bark_stream == null or _shift_bark_player == null:
		return
	var master_vol := float(GameState.settings.get("master_volume", 0.85))
	var eng_vol := float(GameState.settings.get("engine_volume", 0.80)) * master_vol
	if eng_vol <= 0.01:
		return
	_shift_cut_timer = maxf(_shift_cut_timer, 0.045)
	var prof := _get_current_profile()
	var c_pitch := lerpf(1.0, float(prof.get("crackle_pitch", 1.0)), 0.30)
	_shift_bark_player.stream = _shift_bark_stream
	_shift_bark_player.pitch_scale = clampf(
		(0.98 + strength * 0.12 + randf_range(-0.04, 0.04)) * c_pitch, 0.82, 1.30)
	_shift_bark_player.volume_db = linear_to_db(
		maxf(0.0001, clampf(0.58 * strength * eng_vol, 0.0, 0.85)))
	_shift_bark_player.play()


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
		# Runterschalten: Valhalla/F8 und voll getunte Autos knallen ebenfalls.
		if _is_valhalla_bang_profile(prof):
			play_shift_bang(prof, 0.55)
		elif _is_fully_tuned_selected_car():
			play_shift_bang(prof, 0.48)
	elif _is_valhalla_bang_profile(prof):
		# Valhalla/F8: serienmaessiger Pop/Bang bei jedem Hochschalten.
		play_shift_bang(prof, 0.68)
	elif _is_fully_tuned_selected_car():
		# Voll getunte Autos (Motor + Twin-Turbo auf Stufe 4): Pops auch beim Schalten.
		play_shift_bang(prof, 0.58)
	elif target_car.throttle_input > 0.82 and target_car.rpm > 4600.0:
		# Gänge voll durchgezogen und dann geschaltet -> kurzer, schneller DSG-Bark.
		play_dsg_shift_bark(clampf((target_car.rpm - 3800.0) / 3200.0, 0.70, 1.25))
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
	var target_wet := 0.04
	var target_room := 0.30
	var target_damp := 0.68
	var target_tunnel := 0.0

	if target_car:
		# 1. Check exact registered city reverb zones (Stadttor-Viadukt, 220m City-Tunnel, Garage)
		var matched_zone: Dictionary = {}
		if city_builder:
			matched_zone = city_builder.get_reverb_zone_at(target_car.global_position)

		if not matched_zone.is_empty():
			target_wet = clampf(float(matched_zone.get("wet", 0.36)), 0.30, 0.40)
			target_room = clampf(float(matched_zone.get("room_size", 0.78)), 0.62, 0.82)
			target_damp = clampf(float(matched_zone.get("damping", 0.24)), 0.18, 0.36)
			# Tunnels & vaulted stone viaducts: dezent lauter, aber kein Hall-Brei.
			target_tunnel = 1.0 if target_wet >= 0.34 else 0.55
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
				# Gleicher, dezenter Tunnel-Hall wie in den uebrigen Tunneln
				target_wet = 0.36
				target_room = 0.78
				target_damp = 0.24
				target_tunnel = 1.0

	# Fast energetic attack when entering tunnel, lush echoing decay when bursting out!
	var rate := 7.5 if target_wet > current_tunnel_reverb else 2.6
	current_tunnel_reverb = lerpf(current_tunnel_reverb, target_wet, 1.0 - exp(-rate * dt))
	var t_rate := 7.5 if target_tunnel > current_tunnel_factor else 3.2
	current_tunnel_factor = lerpf(current_tunnel_factor, target_tunnel, 1.0 - exp(-t_rate * dt))

	# Enclosed concrete tunnel acoustic amplification -> noticeably LOUDER & RICHER inside tunnels!
	if _engine_bus_idx >= 0:
		AudioServer.set_bus_volume_db(_engine_bus_idx, current_tunnel_factor * 3.6)
	if _exhaust_bus_idx >= 0:
		AudioServer.set_bus_volume_db(_exhaust_bus_idx, current_tunnel_factor * 4.0)

	if _engine_reverb:
		_engine_reverb.dry = 1.0 # Keep 100% direct engine punch so tunnels NEVER sound quieter/distant!
		_engine_reverb.wet = current_tunnel_reverb
		_engine_reverb.room_size = lerpf(_engine_reverb.room_size, target_room, 1.0 - exp(-5.5 * dt))
		_engine_reverb.damping = lerpf(_engine_reverb.damping, target_damp, 1.0 - exp(-5.5 * dt))
	var tf := clampf(current_tunnel_factor, 0.0, 1.0)
	if _fx_reverb:
		_fx_reverb.dry = 1.0
		_fx_reverb.wet = clampf(current_tunnel_reverb * 0.95 + 0.03, 0.05, 0.44)
		_fx_reverb.room_size = lerpf(_fx_reverb.room_size, minf(0.84, target_room + 0.03), 1.0 - exp(-5.5 * dt))
		_fx_reverb.damping = lerpf(_fx_reverb.damping, maxf(0.16, target_damp - 0.02), 1.0 - exp(-5.5 * dt))
		_fx_reverb.predelay_msec = lerpf(_fx_reverb.predelay_msec, lerpf(28.0, 34.0, tf), 1.0 - exp(-5.5 * dt))
		_fx_reverb.hipass = lerpf(_fx_reverb.hipass, lerpf(0.08, 0.06, tf), 1.0 - exp(-5.5 * dt))
	# Tunnel-Slapback: im Tunnel deutlich praesent, mit kurzem Nachhallen der Pops.
	if _fx_delay:
		_fx_delay.dry = 1.0
		_fx_delay.tap1_active = tf > 0.06
		_fx_delay.tap1_level_db = lerpf(-45.0, -13.5, smoothstep(0.0, 0.85, tf))
		_fx_delay.tap2_active = tf > 0.20
		_fx_delay.tap2_level_db = lerpf(-45.0, -19.0, smoothstep(0.15, 1.0, tf))
		_fx_delay.feedback_active = tf > 0.50
		_fx_delay.feedback_level_db = lerpf(-45.0, -24.0, smoothstep(0.45, 1.0, tf))
		_fx_delay.feedback_lowpass = lerpf(3800.0, 2400.0, tf)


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
	if _crash_cooldown > 0.0:
		_crash_cooldown = maxf(0.0, _crash_cooldown - dt)

	_update_tunnel_reverb(dt)

	if target_car:
		var prof := _get_current_profile()
		var pitch_mult: float = float(prof["pitch_mult"])
		var has_turbo: bool = bool(prof["has_turbo"])

		var rpm := target_car.rpm
		var redline_rpm := maxf(5000.0, float(target_car.redline_rpm))
		var rpm_norm := clampf((rpm - 900.0) / maxf(4000.0, redline_rpm - 900.0), 0.0, 1.08)
		var throttle := target_car.throttle_input
		if target_car.nitro_active:
			throttle = 1.0

		# Gas wegnehmen -> kurzer weicher Burble, geschwindigkeitsabhaengig
		# (leise bei niedrigem Tempo, laenger/staerker bei hohem).
		var lift_active := throttle < 0.28 and rpm > 2100.0 and target_car.speed_kmh > 18.0
		if throttle > 0.38:
			_throttle_hold_time = minf(_throttle_hold_time + dt, 3.0)
			_lift_time = 0.0
		else:
			if _prev_throttle > 0.38 and has_turbo and rpm > 4800.0:
				_play_turbo_flutter(clampf((rpm - 4400.0) / 4000.0, 0.4, 1.0))
			_throttle_hold_time = maxf(0.0, _throttle_hold_time - dt * 3.0)
			if lift_active:
				_lift_time += dt
			else:
				_lift_time = 0.0

		var speed := target_car.speed_kmh
		var fast_t := smoothstep(110.0, 190.0, speed)
		var base_gain := clampf(float(prof.get("crackle_gain", 0.0)) * 0.85, 0.0, 0.62) * eng_vol
		var soft_target := 0.0
		if lift_active:
			# Sanftes Abklingen, damit der Effekt besonders bei niedrigem Tempo
			# nicht zu lange nachklingt (und beim Schalten nicht stoert).
			var decay := clampf(1.0 - _lift_time * lerpf(0.42, 0.16, fast_t), 0.18, 1.0)
			soft_target = base_gain * lerpf(0.55, 1.0, clampf(speed / 150.0, 0.0, 1.0)) * decay
		var soft_rate := 14.0 if lift_active else 8.0
		_burble_soft_gain = lerpf(_burble_soft_gain, soft_target, 1.0 - exp(-soft_rate * dt))

		var c_pitch := float(prof.get("crackle_pitch", 1.0))
		var rpm_p := clampf((rpm - 2100.0) / maxf(3000.0, redline_rpm - 2100.0), 0.0, 1.0)
		_set_loop_active(_burble_soft_player, _burble_soft_gain,
			clampf(lerpf(0.88, 1.22, rpm_p) * c_pitch, 0.70, 1.55))

		_prev_throttle = throttle

		var target_load := clampf(throttle * 0.78 + 0.22 + (0.14 if target_car.nitro_active else 0.0), 0.22, 1.12)
		var load_rate := 16.0 if target_load > _smooth_load else 6.5
		_smooth_load = lerpf(_smooth_load, target_load, 1.0 - exp(-load_rate * dt))

		if _engine_lp:
			# Cleanly roll off >7.6 kHz recording hiss while preserving 100% of metallic supercar harmonics
			# (and brighten concrete wall reflections cleanly inside tunnels!)
			var cutoff := lerpf(1650.0, 7600.0, clampf((_smooth_load - 0.22) / 0.85, 0.0, 1.0))
			cutoff = maxf(cutoff, lerpf(1650.0, 6200.0, rpm_norm))
			cutoff += current_tunnel_factor * 1900.0
			_engine_lp.cutoff_hz = clampf(cutoff, 1400.0, 9600.0)
		if _engine_drive:
			var max_drv: float = minf(0.18, float(prof["drive_max"]))
			_engine_drive.drive = lerpf(0.03, max_drv, clampf(_smooth_load * (0.45 + 0.55 * rpm_norm), 0.0, 1.0))

		var target_shift_cut := 0.36 if _shift_cut_timer > 0.0 else 1.0
		_smooth_shift_cut = lerpf(_smooth_shift_cut, target_shift_cut, 1.0 - exp(-42.0 * dt))
		var shift_cut := _smooth_shift_cut

		# 1. Exact-RPM phase-locked dedicated sound banks (Ferrari F8 / BMW M4 / Lamborghini)
		var bank_id: String = str(prof.get("bank", "mech"))
		var bank_mix: float = float(prof.get("bank_mix", 0.0))
		var mech_mix: float = float(prof.get("mech_mix", 1.0))
		var bank_pm: float = float(prof.get("bank_pitch_mult", 1.0))

		_update_rpm_locked_bank(_f8_band_players, F8_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "f8" else 0.0, _smooth_load * shift_cut * eng_vol, redline_rpm)
		_update_rpm_locked_bank(_m4_band_players, M4_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "m4" else 0.0, _smooth_load * shift_cut * eng_vol, redline_rpm)
		_update_rpm_locked_bank(_lambo_band_players, LAMBO_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "lambo" else 0.0, _smooth_load * shift_cut * eng_vol, redline_rpm)
		_update_rpm_locked_bank(_valhalla_band_players, VALHALLA_BAND_RPMS, rpm, bank_pm, bank_mix if bank_id == "valhalla" else 0.0, _smooth_load * shift_cut * eng_vol, redline_rpm)

		# 2. Equal-power 6-band real recorded multi-RPM engine crossfade (unused bands hard-stopped -> ZERO leak!)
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
			var band_gain := weight * mech_mix * (0.58 * _smooth_load) * shift_cut * eng_vol
			_set_loop_active(_band_players[i], band_gain, clampf(rel_pitch, 0.45, 2.45))

		# Deep exhaust sub-growl layer
		var sub_g: float = float(prof["sub_gain"]) * _smooth_load * lerpf(1.02, 0.62, rpm_norm) * shift_cut * eng_vol
		_set_loop_active(_sub_player, sub_g, clampf(lerpf(0.68, 2.35, rpm_norm) * pitch_mult * 0.95, 0.45, 2.8))

		# Twin-turbo spool whine (hard-stopped when off-boost!)
		var turbo_base: float = float(prof["turbo_gain"])
		var boost := clampf((rpm - 2800.0) / maxf(3000.0, redline_rpm - 2800.0), 0.0, 1.0) * throttle
		var turbo_gain := boost * turbo_base * eng_vol * (1.35 if target_car.nitro_active else 1.0)
		_set_loop_active(_turbo_player, turbo_gain, lerpf(0.75, 2.45, clampf(rpm_norm * 0.8 + throttle * 0.25, 0.0, 1.15)))

		# Echte Aufnahme: Reifenquietschen bei Drift, Slide und durchdrehenden Raedern.
		var spin := target_car.wheel_spin_intensity if target_car.speed_kmh > 8.0 else 0.0
		var squeal_target := clampf((spin - 0.14) * 1.10, 0.0, 0.65) * sfx_vol
		_squeal_gain_smooth = lerpf(_squeal_gain_smooth, squeal_target, 1.0 - exp(-12.0 * dt))
		_set_loop_active(_screech_player, _squeal_gain_smooth, lerpf(0.90, 1.14, spin))

		# Nissan Maxima Handbremse: blockierende Hinterraeder bei gezogener Handbremse.
		var locked := target_car.handbrake_active and target_car.speed_kmh > 11.0 and target_car.forward_speed > 2.0
		var hb_target := (0.66 if locked else 0.0) * sfx_vol
		var hb_rate := 16.0 if locked else 9.0
		_hb_gain_smooth = lerpf(_hb_gain_smooth, hb_target, 1.0 - exp(-hb_rate * dt))
		_set_loop_active(_handbrake_player, _hb_gain_smooth,
			lerpf(0.94, 1.08, clampf(target_car.speed_kmh / 120.0, 0.0, 1.0)))

		# Nitro jet roar (hard-stopped unless Nitro is active!)
		var nitro_gain := (0.32 * sfx_vol) if target_car.nitro_active else 0.0
		_set_loop_active(_nitro_player, nitro_gain, 1.0 + rpm_norm * 0.40)

		# Suspension landing thump when dropping onto tarmac
		var spd := target_car.speed_kmh
		var grounded := target_car.grounded_wheels >= 2
		if _prev_grounded == 0 and grounded and spd > 18.0:
			_play_fx_stream(_thump_stream, clampf(spd / 130.0, 0.35, 0.85), randf_range(0.92, 1.08))
		_prev_grounded = target_car.grounded_wheels
	else:
		for bp in _band_players:
			_set_loop_active(bp, 0.0, 1.0)
		for fp in _f8_band_players:
			_set_loop_active(fp, 0.0, 1.0)
		for mp in _m4_band_players:
			_set_loop_active(mp, 0.0, 1.0)
		for lp in _lambo_band_players:
			_set_loop_active(lp, 0.0, 1.0)
		for vp in _valhalla_band_players:
			_set_loop_active(vp, 0.0, 1.0)
		_set_loop_active(_sub_player, 0.0, 1.0)
		_set_loop_active(_turbo_player, 0.0, 1.0)
		_set_loop_active(_screech_player, 0.0, 1.0)
		_set_loop_active(_handbrake_player, 0.0, 1.0)
		_set_loop_active(_burble_soft_player, 0.0, 1.0)
		_set_loop_active(_nitro_player, 0.0, 1.0)
		_squeal_gain_smooth = 0.0
		_hb_gain_smooth = 0.0
		_burble_soft_gain = 0.0
		_lift_time = 0.0

	# Rain droplets ONLY play when actively raining (> 0.12) & outdoors; hard-stopped (0.000) otherwise!
	if _rain_amb_player:
		var rain_i := MaterialLibrary.current_rain_intensity
		var in_garage := target_car == null or target_car.global_position.y < -10.0
		var play_rain := (not in_garage) and (rain_i > 0.12) and (current_tunnel_factor < 0.35) and (target_car.controls_enabled or on_foot_distance_attenuation < 0.99)
		var amb_g := clampf((rain_i - 0.10) / 0.90, 0.0, 1.0) * 0.055 * sfx_vol if play_rain else 0.0
		_set_loop_active(_rain_amb_player, amb_g, lerpf(0.88, 1.08, rain_i))

	var siren_gain := clampf(police_siren_intensity * 0.24 * sfx_vol, 0.0, 0.30) if police_siren_intensity > 0.01 else 0.0
	_set_loop_active(_siren_player, siren_gain, 1.0)


func _update_rpm_locked_bank(
	players: Array[AudioStreamPlayer],
	band_rpms: Array[float],
	rpm: float,
	pitch_mult: float,
	mix: float,
	gain_scale: float,
	redline_rpm: float = 9000.0
) -> void:
	if mix <= 0.001 or players.is_empty():
		for p in players:
			_set_loop_active(p, 0.0, 1.0)
		return
	var rpm_clamped := clampf(rpm, 900.0, maxf(10000.0, redline_rpm * 1.25))
	var cnt := players.size()
	for i in range(cnt):
		var center_rpm: float = band_rpms[i]
		var prev_rpm: float = band_rpms[i - 1] if i > 0 else 650.0
		var next_rpm: float = band_rpms[i + 1] if i < cnt - 1 else 9600.0
		# Schmale Ueberblende genau an den Bandgrenzen: ausserhalb laeuft genau
		# EIN Sample. Breite Ueberlagerung zweier Grundtoene erzeugt Schwebungen.
		var mid_lo := 0.0
		var mid_hi := 99999.0
		if i > 0:
			mid_lo = (band_rpms[i - 1] + center_rpm) * 0.5
		if i < cnt - 1:
			mid_hi = (center_rpm + band_rpms[i + 1]) * 0.5
		var t_lo := clampf(maxf(1.0, center_rpm - prev_rpm) * 0.11, 55.0, 260.0)
		var t_hi := clampf(maxf(1.0, next_rpm - center_rpm) * 0.11, 55.0, 260.0)
		var w := 1.0
		if i > 0:
			w *= smoothstep(mid_lo - t_lo, mid_lo + t_lo, rpm_clamped)
		if i < cnt - 1:
			w *= 1.0 - smoothstep(mid_hi - t_hi, mid_hi + t_hi, rpm_clamped)
		var pitch := clampf((rpm_clamped / center_rpm) * pitch_mult, 0.50, 2.25)
		var presence := lerpf(0.78, 1.24, clampf((rpm_clamped - 2400.0) / maxf(3000.0, redline_rpm - 2400.0), 0.0, 1.0))
		var g := w * mix * 0.62 * presence * gain_scale
		_set_loop_active(players[i], g, pitch)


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


func _gen_soft_rain_patter_loop(duration_s: float) -> AudioStreamWAV:
	# Pure discrete muffled water-droplet taps on car roof — LITERAL ZERO white-noise background bed!
	var count := int(SAMPLE_RATE * duration_s)
	var raw := PackedFloat32Array()
	raw.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9901
	for _d in range(260):
		var start := rng.randi_range(0, count - 1)
		var amp := rng.randf_range(0.05, 0.16)
		var decay := rng.randf_range(190.0, 440.0)
		var freq := rng.randf_range(260.0, 780.0)
		var dlen := mini(360, count)
		for k in range(dlen):
			var t := float(k) / float(SAMPLE_RATE)
			var idx := (start + k) % count
			var env := smoothstep(0.0, 0.0018, t) * exp(-t * decay)
			raw[idx] = clampf(raw[idx] + sin(TAU * freq * t) * env * amp, -0.78, 0.78)
	var fade_n := mini(count / 5, int(SAMPLE_RATE * 0.18))
	var out := raw.duplicate()
	for i in range(fade_n):
		var u := float(i) / float(fade_n)
		out[i] = lerpf(raw[count - fade_n + i], raw[i], u)
	return _pack_pcm16_wav(out, true)


func _gen_suspension_thump() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.22)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 22.0) * smoothstep(0.0, 0.008, t)
		var freq := lerpf(92.0, 42.0, clampf(t / 0.16, 0.0, 1.0))
		buf[i] = sin(TAU * freq * t) * env * 0.78
	return _pack_pcm16_wav(buf, false)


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
	# Clean organic rubber-tire harmonic squeal (ZERO harsh white-noise static!)
	var dur := 0.5
	var count := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var c1 := roundf(760.0 * dur)
	var c2 := roundf(1140.0 * dur)
	var c3 := roundf(1520.0 * dur)
	for i in range(count):
		var u := float(i) / float(count)
		var mod := 0.82 + 0.18 * sin(TAU * 4.0 * u)
		var vib := 0.012 * sin(TAU * 7.0 * u)
		var s := sin(TAU * (c1 * u + vib)) * 0.52 + sin(TAU * (c2 * u - vib * 1.3)) * 0.28 + sin(TAU * c3 * u) * 0.14
		buf[i] = tanh(s * 1.25) * mod * 0.48
	return _pack_pcm16_wav(buf, true)


func _gen_burble_fallback_loop() -> AudioStreamWAV:
	# Synthetischer Ersatz, falls das echte Burble-WAV fehlt: kurze verrauschte Pops.
	var dur := 0.9
	var count := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7712
	var t := 0.0
	while t < dur - 0.06:
		var pop_dur := rng.randf_range(0.025, 0.065)
		var amp := rng.randf_range(0.28, 0.72)
		var freq := rng.randf_range(430.0, 1450.0)
		var decay := rng.randf_range(38.0, 95.0)
		var start := int(t * float(SAMPLE_RATE))
		var n := mini(int(pop_dur * float(SAMPLE_RATE)), count - start)
		for i in range(n):
			var lt := float(i) / float(SAMPLE_RATE)
			var env := smoothstep(0.0, 0.002, lt) * exp(-lt * decay)
			var tone := sin(TAU * freq * lt) * 0.6 + randf_range(-0.4, 0.4)
			buf[start + i] += tone * env * amp
		t += pop_dur + rng.randf_range(0.018, 0.045)
	var f := mini(int(0.05 * float(SAMPLE_RATE)), count)
	for i in range(f):
		var u := float(i) / float(f)
		buf[count - f + i] = lerpf(buf[count - f + i], buf[i], u)
	return _pack_pcm16_wav(buf, true)


func _gen_nitro_loop() -> AudioStreamWAV:
	# Deep warm turbine afterburner whoosh (3-pole low-pass + sub-bass growl, ZERO static hiss!)
	var dur := 0.6
	var count := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var c1 := roundf(125.0 * dur)
	var c2 := roundf(250.0 * dur)
	for i in range(count):
		var u := float(i) / float(count)
		lp1 = lerpf(lp1, rng.randf_range(-1.0, 1.0), 0.06)
		lp2 = lerpf(lp2, lp1, 0.06)
		lp3 = lerpf(lp3, lp2, 0.08)
		var hum := sin(TAU * c1 * u) * 0.42 + sin(TAU * c2 * u) * 0.20
		buf[i] = clampf(lp3 * 2.1 + hum, -0.85, 0.85) * 0.65
	var fade_n := mini(count / 5, int(SAMPLE_RATE * 0.10))
	var out := buf.duplicate()
	for i in range(fade_n):
		var fu := float(i) / float(fade_n)
		out[i] = lerpf(buf[count - fade_n + i], buf[i], fu)
	return _pack_pcm16_wav(out, true)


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


func _gen_crash_tier_wav(tier: int) -> AudioStreamWAV:
	# Physically modeled, warm, punchy automotive impact (0=light bumper, 1=medium crash, 2=heavy collision)
	# ZERO robotic sine buzzers, ZERO harsh clipped white-noise static!
	var dur := 0.28 if tier == 0 else (0.44 if tier == 1 else 0.62)
	var count := int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + tier * 97
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var mid1 := 0.0
	var mid2 := 0.0
	var sub_phase := 0.0
	var body_phase := 0.0

	var base_f0 := 94.0 if tier == 0 else (80.0 if tier == 1 else 70.0)
	var base_f1 := 36.0 if tier == 0 else (26.0 if tier == 1 else 21.0)
	var sub_decay := 20.0 if tier == 0 else (12.5 if tier == 1 else 8.8)
	var crumple_alpha := 0.09 if tier == 0 else (0.14 if tier == 1 else 0.18)

	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var atk := smoothstep(0.0, 0.004, t)

		# 1. Visceral low-end chassis thud (phase-integrated pitch drop -> punchy, never clicky!)
		var f_sub := lerpf(base_f0, base_f1, clampf(t / 0.14, 0.0, 1.0))
		sub_phase += f_sub / float(SAMPLE_RATE)
		var thud := sin(TAU * sub_phase) * exp(-t * sub_decay) * atk * (0.78 if tier < 2 else 0.92)

		# Secondary frame-rebound shockwave for heavy collisions
		if tier == 2 and t > 0.044:
			var t2 := t - 0.044
			thud += sin(TAU * lerpf(98.0, 32.0, clampf(t2 / 0.12, 0.0, 1.0)) * t2) * exp(-t2 * 16.0) * smoothstep(0.0, 0.005, t2) * 0.42

		# 2. Hollow damped car-body knock (low-mid thump, quickly damped, ZERO tonal beep!)
		var f_body := lerpf(168.0, 74.0, clampf(t / 0.075, 0.0, 1.0))
		body_phase += f_body / float(SAMPLE_RATE)
		var body_knock := sin(TAU * body_phase) * exp(-t * 28.0) * atk * 0.34

		# 3. Warm 3-pole low-passed sheet-metal crumple surges (strictly < 1.5 kHz, ZERO harsh hiss!)
		var w := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, crumple_alpha)
		lp2 = lerpf(lp2, lp1, crumple_alpha)
		lp3 = lerpf(lp3, lp2, crumple_alpha * 1.2)
		mid1 = lerpf(mid1, w, 0.24)
		mid2 = lerpf(mid2, mid1, 0.24)
		var band_crumple := (mid2 - lp3) * 0.65 + lp3 * 1.85

		var c_env := exp(-t * (22.0 if tier == 0 else (11.5 if tier == 1 else 7.8))) * atk
		if tier >= 1:
			# Multi-stage organic sheet-metal fold surges
			var pulse2 := exp(-pow((t - 0.036) / 0.022, 2.0)) * 0.65
			var pulse3 := exp(-pow((t - 0.092) / 0.036, 2.0)) * (0.45 if tier == 2 else 0.25)
			c_env = maxf(c_env, (pulse2 + pulse3) * 0.85)
		var crumple := band_crumple * c_env * (0.42 if tier == 0 else (0.68 if tier == 1 else 0.84))

		# Smooth fade-out tail so zero end-click
		var tail_fade := 1.0 - smoothstep(dur - 0.04, dur, t)
		buf[i] = tanh((thud + body_knock + crumple) * 1.15) * 0.86 * tail_fade

	# 4. Subtle realistic debris / trim scatter ticks for medium & heavy impacts (gentle, NOT static!)
	if tier >= 1:
		var ticks := 7 if tier == 1 else 16
		for _k in range(ticks):
			var st_t := rng.randf_range(0.055, dur - 0.09)
			var st_i := int(st_t * float(SAMPLE_RATE))
			var freq := rng.randf_range(950.0, 2350.0)
			var decay := rng.randf_range(95.0, 210.0)
			var amp := rng.randf_range(0.03, 0.09) * (1.25 if tier == 2 else 0.85)
			var dlen := mini(480, count - st_i)
			for j in range(dlen):
				var tj := float(j) / float(SAMPLE_RATE)
				var ev := smoothstep(0.0, 0.001, tj) * exp(-tj * decay)
				buf[st_i + j] = clampf(buf[st_i + j] + sin(TAU * freq * tj) * ev * amp, -0.92, 0.92)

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
	# Kleine Blitze (< 0.85) bekommen den leiseren, nahen Donner.
	var small := intensity < 0.85
	_thunder_player.stream = _thunder_small_stream if small else _thunder_stream
	# Bei echten Aufnahmen nur minimale Tonhoehen-Variation (kein "Chipmunk"-Effekt).
	_thunder_player.pitch_scale = randf_range(0.96, 1.05) if small else randf_range(0.94, 1.06)
	var vol_factor := 0.52 if small else 0.65
	_thunder_player.volume_db = linear_to_db(maxf(0.0001, clampf(intensity, 0.35, 1.0) * vol_factor * sfx_vol))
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
