extends Node
## 全局单例：背景音乐、环境声与音效

const MUSIC := {
	"menu": "res://assets/audio/bgm_menu.wav",
	"village": "res://assets/audio/bgm_village.wav",
	"wild": "res://assets/audio/bgm_wild.wav",
	"battle": "res://assets/audio/bgm_battle.wav",
	"town": "res://assets/audio/bgm_town.wav",
	"fort": "res://assets/audio/bgm_fort.wav",
	"swamp": "res://assets/audio/bgm_swamp.wav",
	"snow": "res://assets/audio/bgm_snow.wav",
	"mech": "res://assets/audio/bgm_mech.wav",
}
const AMBIENT := "res://assets/audio/amb_birds.wav"
const SFX := {
	"step": ["res://assets/audio/sfx_step_0.wav", "res://assets/audio/sfx_step_1.wav", "res://assets/audio/sfx_step_2.wav"],
	"ui_move": ["res://assets/audio/sfx_ui_move.wav"],
	"ui_click": ["res://assets/audio/sfx_ui_click.wav"],
	"ui_start": ["res://assets/audio/sfx_ui_start.wav"],
	"swing": ["res://assets/audio/sfx_swing.wav"],
	"hit": ["res://assets/audio/sfx_hit.wav"],
	"coin": ["res://assets/audio/sfx_coin.wav"],
	"quest": ["res://assets/audio/sfx_quest.wav"],
	"talk": ["res://assets/audio/sfx_talk.wav"],
	"encounter": ["res://assets/audio/sfx_encounter.wav"],
	"victory": ["res://assets/audio/sfx_victory.wav"],
	"defeat": ["res://assets/audio/sfx_defeat.wav"],
	"buy": ["res://assets/audio/sfx_buy.wav"],
}

var music_volume := 0.8
var sfx_volume := 0.9

var _music: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _cache := {}
var _current_music := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -16.0
	add_child(_ambient)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_apply_volumes()


func _load(path: String, looped := false) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if looped and s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	_cache[path] = s
	return s


func _apply_volumes() -> void:
	_music.volume_db = linear_to_db(maxf(music_volume, 0.0001)) - 7.0
	for p in _pool:
		p.volume_db = linear_to_db(maxf(sfx_volume, 0.0001))


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()


func play_music(key: String) -> void:
	if key == _current_music and _music.playing:
		return
	var s := _load(MUSIC.get(key, ""), true)
	if s == null:
		return
	_current_music = key
	_music.stream = s
	_music.play()


func play_ambient(on: bool) -> void:
	if on:
		var s := _load(AMBIENT, true)
		if s != null and not _ambient.playing:
			_ambient.stream = s
			_ambient.play()
	else:
		_ambient.stop()


func play_sfx(key: String, volume_db := 0.0, pitch := 1.0) -> void:
	var paths: Array = SFX.get(key, [])
	if paths.is_empty():
		return
	var s := _load(paths[randi() % paths.size()])
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = linear_to_db(maxf(sfx_volume, 0.0001)) + volume_db
			p.pitch_scale = pitch
			p.play()
			return


## 停掉所有声音 (退出前调用)
func stop_all() -> void:
	for p: AudioStreamPlayer in [_music, _ambient] + _pool:
		if is_instance_valid(p):
			p.stop()


func _exit_tree() -> void:
	stop_all()
	for p: AudioStreamPlayer in [_music, _ambient] + _pool:
		if is_instance_valid(p):
			p.stream = null
	_cache.clear()
