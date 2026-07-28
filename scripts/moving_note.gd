class_name MovingNote
extends MeshInstance3D


var gameplay_clock: GameplayClock

var spawn_position: Vector3
var target_position: Vector3
var movement_direction: Vector3

var note_speed: float = 5.0
var miss_window: float = 0.15
var approach_time: float = 0.0

var lane: int = -1
var hit_time: float = 0.0
var spawn_time: float = 0.0

var is_active: bool = false
var was_judged: bool = false


func setup(
	new_gameplay_clock: GameplayClock,
	new_spawn_marker: Marker3D,
	new_target_marker: Marker3D,
	new_note_speed: float,
	new_miss_window: float,
	new_lane: int,
	new_hit_time: float
) -> bool:
	if new_gameplay_clock == null:
		push_error("MovingNote: Gameplay Clock has not been assigned.")
		return false

	if new_spawn_marker == null:
		push_error("MovingNote: Spawn Marker has not been assigned.")
		return false

	if new_target_marker == null:
		push_error("MovingNote: Target Marker has not been assigned.")
		return false

	if new_note_speed <= 0.0:
		push_error("MovingNote: Note Speed must be greater than 0.")
		return false

	if new_miss_window <= 0.0:
		push_error("MovingNote: Miss Window must be greater than 0.")
		return false

	gameplay_clock = new_gameplay_clock
	spawn_position = new_spawn_marker.global_position
	target_position = new_target_marker.global_position

	note_speed = new_note_speed
	miss_window = new_miss_window
	lane = new_lane
	hit_time = new_hit_time

	was_judged = false
	is_active = false

	var travel_vector: Vector3 = target_position - spawn_position
	var approach_distance: float = travel_vector.length()

	if approach_distance <= 0.0:
		push_error(
			"MovingNote: Spawn and Target cannot be in the same position."
		)
		return false

	movement_direction = travel_vector.normalized()
	approach_time = approach_distance / note_speed
	spawn_time = hit_time - approach_time

	global_position = spawn_position
	is_active = true

	update_position()
	return true


func _process(_delta: float) -> void:
	if not is_active or was_judged:
		return

	if gameplay_clock == null:
		return

	update_position()

	var current_time: float = gameplay_clock.get_gameplay_time()

	if current_time > hit_time + miss_window:
		register_miss()


func update_position() -> void:
	if gameplay_clock == null:
		return

	var current_time: float = gameplay_clock.get_gameplay_time()

	if current_time <= hit_time:
		move_toward_target(current_time)
	else:
		move_past_target(current_time)


func move_toward_target(current_time: float) -> void:
	var progress: float = inverse_lerp(
		spawn_time,
		hit_time,
		current_time
	)

	progress = clampf(progress, 0.0, 1.0)

	global_position = spawn_position.lerp(
		target_position,
		progress
	)


func move_past_target(current_time: float) -> void:
	var late_elapsed: float = current_time - hit_time

	global_position = (
		target_position
		+ movement_direction * note_speed * late_elapsed
	)


func register_miss() -> void:
	if was_judged:
		return

	was_judged = true
	is_active = false

	var current_time: float = gameplay_clock.get_gameplay_time()
	var timing_error: float = current_time - hit_time

	print(
		"Note missed on lane ",
		lane,
		". Hit time: ",
		hit_time,
		". Current time: ",
		current_time,
		". Timing error: ",
		timing_error,
		" seconds"
	)

	queue_free()
