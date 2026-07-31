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

	if not has_stream_playback():
		push_error("MusicPlayer: Music failed to start.")
		return false

	music_started.emit()
	return true


func pause_music() -> bool:
	if not has_stream_playback() or stream_paused:
		return false

	stream_paused = true
	music_paused.emit()
	return true


func resume_music() -> bool:
	# `playing` is not a reliable way to detect a paused playback.
	# Godot provides has_stream_playback() specifically for this case.
	if not has_stream_playback() or not stream_paused:
		return false

	stream_paused = false
	music_resumed.emit()
	return true


func stop_music() -> void:
	var had_active_playback: bool = has_stream_playback()

	stop()
	stream_paused = false

	if had_active_playback:
		music_stopped.emit()


func get_raw_playback_time() -> float:
	if not has_stream_playback():
		return 0.0

	return get_playback_position()


func has_active_playback() -> bool:
	return has_stream_playback()


func _on_finished() -> void:
	stream_paused = false
	music_finished.emit()
