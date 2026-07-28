class_name MusicPlayer
extends AudioStreamPlayer


signal music_started
signal music_paused
signal music_resumed
signal music_stopped
signal music_finished


func _ready() -> void:
	finished.connect(_on_finished)


func start_music(from_position: float = 0.0) -> bool:
	if stream == null:
		push_error("MusicPlayer: No music stream assigned.")
		return false

	var safe_position: float = maxf(from_position, 0.0)

	stream_paused = false
	play(safe_position)

	if not playing:
		push_error("MusicPlayer: Music failed to start.")
		return false

	music_started.emit()
	return true


func pause_music() -> void:
	if not playing or stream_paused:
		return

	stream_paused = true
	music_paused.emit()


func resume_music() -> void:
	if not playing or not stream_paused:
		return

	stream_paused = false
	music_resumed.emit()


func stop_music() -> void:
	var had_active_playback: bool = playing or stream_paused

	stop()
	stream_paused = false

	if had_active_playback:
		music_stopped.emit()


func get_raw_playback_time() -> float:
	if not playing:
		return 0.0

	return get_playback_position()


func _on_finished() -> void:
	stream_paused = false
	music_finished.emit()
