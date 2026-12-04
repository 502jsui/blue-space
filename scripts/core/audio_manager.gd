extends Node

const MUSIC_FALLBACK := {"intermission": "prepare"}

var _music: AudioStreamPlayer
var _effects: AudioStreamPlayer
var _interface: AudioStreamPlayer
var _music_positions: Dictionary[String, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _make_player("Music")
	_effects = _make_player("SFX", 4)
	_interface = _make_player("UI", 2)
	apply_volumes()


func play_music(id: String, resume_track: bool = false) -> void:
	if not resume_track:
		_music_positions.clear()
	var stream := _find_stream("music", id)
	if stream == null and MUSIC_FALLBACK.has(id):
		stream = _find_stream("music", MUSIC_FALLBACK[id])
	if stream == null or DisplayServer.get_name() == "headless":
		_music.stop()
	elif _music.stream != stream or not _music.playing:
		if resume_track and _music.playing:
			_music_positions[_music.stream.resource_path] = _music.get_playback_position()
		if stream is AudioStreamMP3:
			stream.loop = true
		_music.stream = stream
		_music.play(_music_positions.get(stream.resource_path, 0.0))


func play_sfx(id: String, ui := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := _find_stream("sfx", id)
	if stream == null:
		return
	var player := _interface if ui else _effects
	player.stream = stream
	player.play()


func apply_volumes() -> void:
	for player in [_music, _effects, _interface]:
		if player == null:
			continue
		var volume := AppSettings.music_volume if player == _music else AppSettings.sfx_volume
		var index := AudioServer.get_bus_index(player.bus)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.001)))
		AudioServer.set_bus_mute(index, volume <= 0.001)


func _find_stream(group: String, id: String) -> AudioStream:
	for extension in ["mp3", "wav", "ogg"]:
		var path := "res://resources/audio/%s/%s.%s" % [group, id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _make_player(bus: String, polyphony := 1) -> AudioStreamPlayer:
	if AudioServer.get_bus_index(bus) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.max_polyphony = polyphony
	add_child(player)
	return player
