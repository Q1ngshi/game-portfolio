extends Node
## ============================================================================
## AudioDirector — 音乐 + 音效的唯一出口（v11）
## ----------------------------------------------------------------------------
## 纪律
##   ① **缺素材 = 静音**，绝不报错、绝不阻塞：作/编曲由制作人产出，代码先铺管道
##   ② 视图层只调 play_music(key) / play_sfx(name)，不碰 AudioServer / 不碰文件路径
##   ③ 总线在运行时建（Master → Music / SFX），音量唯一出处是 params 的 AUDIO_*_DB
## 对外接口
##   play_music(key) / play_sfx(name) / has_music(key) / has_sfx(name) / current_key()
## ============================================================================

const P = preload("res://config/params.gd")

const MUSIC_FADE_DB: float = -40.0

var _music: Array = []            # 两个 AudioStreamPlayer（交叉淡入淡出用）
var _music_cur: int = 0
var _music_key: String = ""
var _tween: Tween
var _sfx: Array = []
var _sfx_next: int = 0
var _sfx_cache: Dictionary = {}   # name -> AudioStream（null = 没有素材，缓存住不反复查盘）
var _music_cache: Dictionary = {} # key -> AudioStream

func _ready() -> void:
	add_to_group("audio_director")
	_ensure_buses()
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.name = "Music%d" % i
		p.bus = P.AUDIO_BUS_MUSIC
		p.volume_db = MUSIC_FADE_DB
		add_child(p)
		_music.append(p)
	for i in range(P.AUDIO_SFX_VOICES):
		var s := AudioStreamPlayer.new()
		s.name = "Sfx%d" % i
		s.bus = P.AUDIO_BUS_SFX
		s.volume_db = P.AUDIO_SFX_DB
		add_child(s)
		_sfx.append(s)

## 总线：Master 下挂 Music / SFX。重复调用安全（界面来回切不会叠总线）
func _ensure_buses() -> void:
	for entry in [[P.AUDIO_BUS_MUSIC, P.AUDIO_MUSIC_DB], [P.AUDIO_BUS_SFX, P.AUDIO_SFX_DB]]:
		var bus_name: String = String(entry[0])
		var db: float = float(entry[1])
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx < 0:
			idx = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, P.AUDIO_BUS_MASTER)
		AudioServer.set_bus_volume_db(idx, db)

# ---------------------------------------------------------------- 音乐
## 切曲：淡出旧的、淡入新的。同 key 重复调用直接返回（每帧调也不会重播）
func play_music(key: String) -> void:
	if key == _music_key:
		return
	_music_key = key
	var stream: AudioStream = _music_stream(key)
	var old: AudioStreamPlayer = _music[_music_cur]
	if stream == null:
		_fade_to(old, MUSIC_FADE_DB, true)
		return
	_music_cur = 1 - _music_cur
	var nxt: AudioStreamPlayer = _music[_music_cur]
	nxt.stream = stream
	nxt.volume_db = MUSIC_FADE_DB
	nxt.play()
	_fade_to(nxt, P.AUDIO_MUSIC_DB, false)
	_fade_to(old, MUSIC_FADE_DB, true)

func _fade_to(p: AudioStreamPlayer, db: float, stop_after: bool) -> void:
	if p == null:
		return
	var t := create_tween()
	t.tween_property(p, "volume_db", db, P.AUDIO_FADE_SEC)
	if stop_after:
		t.tween_callback(p.stop)

func _music_stream(key: String) -> AudioStream:
	if _music_cache.has(key):
		return _music_cache[key]
	var path: String = _resolve(P.audio_music_path(key))
	var s: AudioStream = null
	if path != "":
		s = load(path)
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		elif s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_music_cache[key] = s
	return s

## 素材探测：先按约定扩展名找，找不到再试 .wav。
## 为什么需要：制作人可能交 WAV（Godot 里音乐走 Vorbis 更省，但 WAV 也能播），
## 而**占位草图就是 WAV** —— 之后交了 .ogg，会自动优先用 .ogg（同名不同扩展名，.ogg 先查）。
func _resolve(path: String) -> String:
	if path == "":
		return ""
	if ResourceLoader.exists(path):
		return path
	if path.ends_with(".ogg"):
		var alt: String = path.get_basename() + ".wav"
		if ResourceLoader.exists(alt):
			return alt
	return ""

func current_key() -> String:
	return _music_key

## 当前音乐轨的时长（秒）。headless 下 AudioServer 是 dummy，`playing` 不可信，
## 所以验收看"载入了多长"而不是"在不在播"。
func _music_len(key: String) -> float:
	var s: AudioStream = _music_stream(key)
	if s == null:
		return 0.0
	return s.get_length()

func has_music(key: String) -> bool:
	return _music_stream(key) != null

# ---------------------------------------------------------------- 音效
## 池化播放：优先用空闲声部；全忙就抢最早的。没有素材返回 false（静默跳过）
## v210：伤害档位 → 音高/音量。
## pitch < 1 时播放变慢，天然拖出更长的尾巴（重击更沉、更久）。
const TIER_PITCH: Array = [1.12, 1.00, 0.86, 0.70]
const TIER_GAIN_DB: Array = [-1.0, 0.0, 1.5, 3.0]


## 按档位播（0 轻 ~ 3 重）；越重越低、越响、尾巴越长
func play_sfx_tier(name: String, tier: int) -> bool:
	var i: int = clampi(tier, 0, TIER_PITCH.size() - 1)
	return _play(name, float(TIER_PITCH[i]), float(TIER_GAIN_DB[i]))


func _play(name: String, pitch: float, gain_db: float) -> bool:
	var stream: AudioStream = _sfx_stream(name)
	if stream == null:
		return false
	var p: AudioStreamPlayer = null
	for cand in _sfx:
		if not (cand as AudioStreamPlayer).playing:
			p = cand
			break
	if p == null:
		p = _sfx[_sfx_next]
		_sfx_next = (_sfx_next + 1) % _sfx.size()
	p.stream = stream
	p.volume_db = P.AUDIO_SFX_DB + gain_db
	p.pitch_scale = pitch
	p.play()
	return true


func play_sfx(name: String) -> bool:
	var stream: AudioStream = _sfx_stream(name)
	if stream == null:
		return false
	var p: AudioStreamPlayer = null
	for cand in _sfx:
		if not (cand as AudioStreamPlayer).playing:
			p = cand
			break
	if p == null:
		p = _sfx[_sfx_next]
		_sfx_next = (_sfx_next + 1) % _sfx.size()
	p.stream = stream
	p.volume_db = P.AUDIO_SFX_DB
	p.pitch_scale = 1.0
	p.play()
	return true

func _sfx_stream(name: String) -> AudioStream:
	if _sfx_cache.has(name):
		return _sfx_cache[name]
	var path: String = _resolve(P.audio_sfx_path(name))
	var s: AudioStream = null
	if path != "":
		s = load(path)
	if s == null:
		# v203：程序生成的 wav 没有 .import（没进过编辑器导入流程），
		# 直接在运行时从磁盘解码，避免"文件名对了但静音"。
		var wav_path: String = P.AUDIO_SFX_DIR + "/" + name + ".wav"
		var pair_path: String = P.AUDIO_SFX_DIR + "/pairs/" + name + ".wav"
		if FileAccess.file_exists(wav_path):
			s = AudioStreamWAV.load_from_file(wav_path)
		elif FileAccess.file_exists(pair_path):
			# v204：材质两两组合音（hit_rock_metal 等）
			s = AudioStreamWAV.load_from_file(pair_path)
	_sfx_cache[name] = s
	return s

func has_sfx(name: String) -> bool:
	return _sfx_stream(name) != null

## 调试/验收用：当前实际挂了几条总线、几条声部
func snapshot() -> Dictionary:
	return {
		"music_key": _music_key,
		"music_bus": AudioServer.get_bus_index(P.AUDIO_BUS_MUSIC),
		"sfx_bus": AudioServer.get_bus_index(P.AUDIO_BUS_SFX),
		"sfx_voices": _sfx.size(),
		"len": _music_len(_music_key),
		"has_galaxy": has_music("galaxy"),
	}
