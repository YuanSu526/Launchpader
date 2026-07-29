class_name MovingNote
extends MeshInstance3D


var gameplay_clock: GameplayClock
var note_motion_controller: NoteMotionController

var spawn_position: Vector3
var target_position: Vector3
var travel_displacement: float = 0.0

var motion_plan: Dictionary = {}

var miss_window: float = 0.15
var approach_time: float = 0.0

var lane: int = -1
var hit_time: float = 0.0
var spawn_time: float = 0.0

var is_active: bool = false
var was_judged: bool = false


func setup(
	new_gameplay_clock: GameplayClock,
	new_note_motion_controller: NoteMotionController,
	new_spawn_marker: Marker3D,
	new_target_marker: Marker3D,
	new_motion_plan: Dictionary,
	new_miss_window: float,
	new_lane: int,
	new_hit_time: float
) -> bool:
	if new_gameplay_clock == null:
		push_error(
			"MovingNote: Gameplay Clock has not been assigned."
		)
		return false

	if new_note_motion_controller == null:
		push_error(
			"MovingNote: Note Motion Controller has not been assigned."
		)
		return false

	if new_spawn_marker == null:
		push_error(
			"MovingNote: Spawn Marker has not been assigned."
		)
		return false

	if new_target_marker == null:
		push_error(
			"MovingNote: Target Marker has not been assigned."
		)
		return false

	if new_motion_plan.is_empty():
		push_error(
			"MovingNote: Motion Plan cannot be empty."
		)
		return false

	if not new_note_motion_controller.validate_motion_plan(
		new_motion_plan
	):
		push_error(
			"MovingNote: Motion Plan is invalid."
		)
		return false

	if new_miss_window <= 0.0:
		push_error(
			"MovingNote: Miss Window must be greater than 0."
		)
		return false

	if new_lane < 0 or new_lane > 15:
		push_error(
			"MovingNote: Lane must be between 0 and 15."
		)
		return false

	if new_hit_time < 0.0:
		push_error(
			"MovingNote: Hit Time cannot be negative."
		)
		return false

	gameplay_clock = new_gameplay_clock
	note_motion_controller = new_note_motion_controller

	spawn_position = new_spawn_marker.global_position
	target_position = new_target_marker.global_position

	travel_displacement = spawn_position.distance_to(
		target_position
	)

	if travel_displacement <= 0.0:
		push_error(
			"MovingNote: Spawn and Target cannot be in the same position."
		)
		return false

	motion_plan = new_motion_plan.duplicate(true)

	var planned_hit_time: float = float(
		motion_plan["hit_time"]
	)

	var planned_travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)

	if not is_equal_approx(
		planned_hit_time,
		new_hit_time
	):
		push_error(
			"MovingNote: Motion Plan Hit Time does not match note Hit Time."
		)
		return false

	if not is_equal_approx(
		planned_travel_displacement,
		travel_displacement
	):
		push_error(
			(
				"MovingNote: Motion Plan Travel Displacement "
				+ "does not match the lane."
			)
		)
		return false

	miss_window = new_miss_window
	lane = new_lane
	hit_time = new_hit_time

	spawn_time = float(
		motion_plan["spawn_time"]
	)

	approach_time = hit_time - spawn_time

	was_judged = false
	is_active = false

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

	var current_time: float = (
		gameplay_clock.get_gameplay_time()
	)

	if current_time > hit_time + miss_window:
		register_miss()


func update_position() -> void:
	if gameplay_clock == null:
		return

	if note_motion_controller == null:
		return

	if motion_plan.is_empty():
		return

	var current_time: float = (
		gameplay_clock.get_gameplay_time()
	)

	var progress: float = (
		note_motion_controller.get_note_progress(
			motion_plan,
			current_time
		)
	)

	global_position = (
		spawn_position
		+ (
			target_position - spawn_position
		) * progress
	)


func register_miss() -> void:
	if was_judged:
		return

	was_judged = true
	is_active = false

	var current_time: float = (
		gameplay_clock.get_gameplay_time()
	)

	var timing_error: float = (
		current_time - hit_time
	)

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
