class_name GameplayClock
extends Node


signal clock_started
signal clock_paused
signal clock_resumed
signal clock_stopped
signal clock_finished


@export_category("References")
@export var music_player: MusicPlayer

@export_category("Timing")
@export var compensate_output_latency: bool = true


var gameplay_time: float = 0.0
var previous_gameplay_time: float = 0.0

var is_running: bool = false
var is_paused: bool = false


func _ready() -> void:
	if music_player == null:
		push_error("GameplayClock: MusicPlayer reference is missing.")
		return

	music_player.music_finished.connect(_on_music_finished)
	
	start_gameplay()


func _process(_delta: float) -> void:
	if not is_running or is_paused:
		return

	update_gameplay_time()


func start_gameplay(from_position: float = 0.0) -> void:
	if music_player == null:
		push_error("GameplayClock: MusicPlayer reference is missing.")
		return

	var safe_position: float = maxf(from_position, 0.0)

	if not music_player.start_music(safe_position):
		is_running = false
		is_paused = false
		return

	gameplay_time = calculate_gameplay_time()
	previous_gameplay_time = gameplay_time

	is_running = true
	is_paused = false

	clock_started.emit()


func pause_gameplay() -> void:
	if not is_running or is_paused:
		return

	update_gameplay_time()
	music_player.pause_music()

	is_paused = true
	clock_paused.emit()


func resume_gameplay() -> void:
	if not is_running or not is_paused:
		return

	music_player.resume_music()

	is_paused = false
	update_gameplay_time()
	clock_resumed.emit()


func stop_gameplay() -> void:
	if not is_running and not is_paused:
		return

	is_running = false
	is_paused = false

	gameplay_time = 0.0
	previous_gameplay_time = 0.0

	music_player.stop_music()
	clock_stopped.emit()


func update_gameplay_time() -> void:
	if music_player == null:
		return

	if not music_player.playing:
		return

	var new_time: float = calculate_gameplay_time()

	# Audio and game threads can produce tiny backward changes.
	# Gameplay time must remain monotonic during one play session.
	if new_time >= previous_gameplay_time:
		gameplay_time = new_time
		previous_gameplay_time = new_time


func calculate_gameplay_time() -> float:
	if music_player == null or not music_player.playing:
		return gameplay_time

	var new_time: float = music_player.get_raw_playback_time()
	new_time += AudioServer.get_time_since_last_mix()

	if compensate_output_latency:
		new_time -= AudioServer.get_output_latency()

	return maxf(new_time, 0.0)


func get_gameplay_time() -> float:
	return gameplay_time


func can_process_gameplay() -> bool:
	return is_running and not is_paused


func _on_music_finished() -> void:
	if not is_running and not is_paused:
		return

	# Preserve the last valid gameplay time for results/debugging.
	update_gameplay_time()

	is_running = false
	is_paused = false

	clock_finished.emit()
