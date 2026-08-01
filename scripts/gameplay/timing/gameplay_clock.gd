class_name GameplayClock
extends Node


signal clock_started
signal clock_paused
signal clock_resumed
signal clock_stopped
signal clock_finished


@export_category("References")
@export var music_player: MusicPlayer

@export_category("Testing")
@export var auto_start_gameplay: bool = true

@export_category("Timing")
@export var compensate_output_latency: bool = true
@export_range(0.0, 10.0, 0.1)
var lead_in_time: float = 3.0

@export_category("Pause")
@export var pause_action: StringName = &"ui_cancel"


var gameplay_time: float = 0.0
var previous_gameplay_time: float = 0.0

var is_running: bool = false
var is_paused: bool = false
var is_in_lead_in: bool = false


func _ready() -> void:
	if music_player == null:
		push_error("GameplayClock: MusicPlayer reference is missing.")
		return

	music_player.music_finished.connect(_on_music_finished)

	if auto_start_gameplay:
		start_gameplay()


func _process(delta: float) -> void:
	if not is_running or is_paused:
		return

	if is_in_lead_in:
		update_lead_in(delta)
		return

	update_gameplay_time()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.echo:
		return

	if event.is_action_pressed(pause_action):
		toggle_pause()
		get_viewport().set_input_as_handled()


func start_gameplay(from_position: float = 0.0) -> void:
	if music_player == null:
		push_error("GameplayClock: MusicPlayer reference is missing.")
		return

	if not is_finite(lead_in_time) or lead_in_time < 0.0:
		push_error(
			"GameplayClock: Lead-in Time must be finite and non-negative."
		)
		return

	if not is_finite(from_position):
		push_error("GameplayClock: Start position must be finite.")
		return

	var safe_position: float = maxf(from_position, 0.0)

	# Lead-in belongs to the normal start at music position 0. Starting from
	# another music position remains immediate for future seek/debug support.
	if lead_in_time > 0.0 and is_zero_approx(safe_position):
		music_player.stop_music()

		gameplay_time = -lead_in_time
		previous_gameplay_time = gameplay_time

		is_running = true
		is_paused = false
		is_in_lead_in = true

		clock_started.emit()
		return

	if not music_player.start_music(safe_position):
		is_running = false
		is_paused = false
		is_in_lead_in = false
		return

	gameplay_time = calculate_gameplay_time()
	previous_gameplay_time = gameplay_time

	is_running = true
	is_paused = false
	is_in_lead_in = false

	clock_started.emit()


func pause_gameplay() -> void:
	if not is_running or is_paused:
		return

	if is_in_lead_in:
		is_paused = true
		clock_paused.emit()
		return

	update_gameplay_time()

	if not music_player.pause_music():
		push_error("GameplayClock: Music could not be paused.")
		return

	is_paused = true
	clock_paused.emit()


func toggle_pause() -> void:
	if not is_running:
		return

	if is_paused:
		resume_gameplay()
	else:
		pause_gameplay()


func resume_gameplay() -> void:
	if not is_running or not is_paused:
		return

	if is_in_lead_in:
		is_paused = false
		clock_resumed.emit()
		return

	if not music_player.resume_music():
		push_error("GameplayClock: Music could not be resumed.")
		return

	is_paused = false
	update_gameplay_time()
	clock_resumed.emit()


func stop_gameplay() -> void:
	if not is_running and not is_paused:
		return

	is_running = false
	is_paused = false
	is_in_lead_in = false

	gameplay_time = 0.0
	previous_gameplay_time = 0.0

	music_player.stop_music()
	clock_stopped.emit()


func update_lead_in(delta: float) -> void:
	if not is_in_lead_in:
		return

	if not is_finite(delta) or delta < 0.0:
		push_error("GameplayClock: Process delta must be finite and non-negative.")
		return

	gameplay_time = minf(gameplay_time + delta, 0.0)
	previous_gameplay_time = gameplay_time

	if gameplay_time < 0.0:
		return

	if not music_player.start_music(0.0):
		push_error("GameplayClock: Music could not start after the lead-in.")
		is_running = false
		is_paused = false
		is_in_lead_in = false
		return

	is_in_lead_in = false
	gameplay_time = 0.0
	previous_gameplay_time = 0.0


func update_gameplay_time() -> void:
	if music_player == null:
		return

	if not music_player.has_active_playback():
		return

	var new_time: float = calculate_gameplay_time()

	# Audio and game threads can produce tiny backward changes.
	# Gameplay time must remain monotonic during one play session.
	if new_time >= previous_gameplay_time:
		gameplay_time = new_time
		previous_gameplay_time = new_time


func calculate_gameplay_time() -> float:
	if (
		music_player == null
		or not music_player.has_active_playback()
		or music_player.stream_paused
	):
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
	is_in_lead_in = false

	clock_finished.emit()
