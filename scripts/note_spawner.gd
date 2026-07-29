class_name NoteSpawner
extends Node


@export_category("References")
@export var gameplay_clock: GameplayClock
@export var note_motion_controller: NoteMotionController
@export var notes_root: Node3D
@export var spawn_points_root: Node3D
@export var targets_root: Node3D

@export_category("Note")
@export var note_scene: PackedScene


func _ready() -> void:
	validate_references()


func validate_references() -> bool:
	if gameplay_clock == null:
		push_error(
			"NoteSpawner: Gameplay Clock has not been assigned."
		)
		return false

	if note_motion_controller == null:
		push_error(
			"NoteSpawner: Note Motion Controller has not been assigned."
		)
		return false

	if notes_root == null:
		push_error(
			"NoteSpawner: Notes Root has not been assigned."
		)
		return false

	if spawn_points_root == null:
		push_error(
			"NoteSpawner: Spawn Points Root has not been assigned."
		)
		return false

	if targets_root == null:
		push_error(
			"NoteSpawner: Targets Root has not been assigned."
		)
		return false

	if note_scene == null:
		push_error(
			"NoteSpawner: Note Scene has not been assigned."
		)
		return false

	return true


func get_current_gameplay_time() -> float:
	if gameplay_clock == null:
		push_error(
			"NoteSpawner: Gameplay Clock has not been assigned."
		)
		return 0.0

	return gameplay_clock.get_gameplay_time()


func get_approach_time(lane: int) -> float:
	if note_motion_controller == null:
		push_error(
			"NoteSpawner: Note Motion Controller has not been assigned."
		)
		return 0.0

	var lane_markers: Dictionary = get_lane_markers(lane)

	if lane_markers.is_empty():
		return 0.0

	var spawn_marker: Marker3D = lane_markers["spawn_marker"]
	var target_marker: Marker3D = lane_markers["target_marker"]

	var travel_displacement: float = (
		spawn_marker.global_position.distance_to(
			target_marker.global_position
		)
	)

	return note_motion_controller.get_approach_time(
		travel_displacement
	)


func spawn_note(lane: int) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	var lane_markers: Dictionary = get_lane_markers(lane)

	if lane_markers.is_empty():
		return

	var spawn_marker: Marker3D = lane_markers["spawn_marker"]
	var target_marker: Marker3D = lane_markers["target_marker"]

	var travel_displacement: float = (
		spawn_marker.global_position.distance_to(
			target_marker.global_position
		)
	)

	var approach_time: float = (
		note_motion_controller.get_approach_time(
			travel_displacement
		)
	)

	if approach_time <= 0.0:
		push_error(
			"NoteSpawner: Could not calculate a valid Approach Time."
		)
		return

	var hit_time: float = (
		get_current_gameplay_time()
		+ approach_time
	)

	spawn_note_at_hit_time(
		lane,
		hit_time
	)


func spawn_note_at_hit_time(
	lane: int,
	hit_time: float
) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if lane < 0 or lane > 15:
		push_error(
			"NoteSpawner: Lane must be between 0 and 15."
		)
		return

	if hit_time < 0.0:
		push_error(
			"NoteSpawner: Hit Time cannot be negative."
		)
		return

	var current_time: float = get_current_gameplay_time()

	if current_time > hit_time + NoteJudge.BAD_WINDOW:
		push_warning(
			"NoteSpawner: Refused to spawn an expired note. "
			+ "Lane: %d, Hit time: %.3f, Current time: %.3f"
			% [
				lane,
				hit_time,
				current_time
			]
		)
		return

	var lane_markers: Dictionary = get_lane_markers(lane)

	if lane_markers.is_empty():
		return

	var spawn_marker: Marker3D = lane_markers["spawn_marker"]
	var target_marker: Marker3D = lane_markers["target_marker"]

	var travel_displacement: float = (
		spawn_marker.global_position.distance_to(
			target_marker.global_position
		)
	)

	if travel_displacement <= 0.0:
		push_error(
			(
				"NoteSpawner: Travel Displacement "
				+ "must be greater than 0."
			)
		)
		return

	var motion_plan: Dictionary = (
		note_motion_controller.build_default_motion_plan(
			hit_time,
			travel_displacement
		)
	)

	if motion_plan.is_empty():
		push_error(
			"NoteSpawner: Could not build a valid Motion Plan."
		)
		return

	var note := note_scene.instantiate() as MovingNote

	if note == null:
		push_error(
			"NoteSpawner: Note scene root must use the MovingNote script."
		)
		return

	notes_root.add_child(note)

	var setup_succeeded: bool = note.setup(
		gameplay_clock,
		note_motion_controller,
		spawn_marker,
		target_marker,
		motion_plan,
		NoteJudge.BAD_WINDOW,
		lane,
		hit_time
	)

	if not setup_succeeded:
		note.queue_free()
		return

	var spawn_time: float = float(
		motion_plan["spawn_time"]
	)

	var approach_time: float = (
		hit_time - spawn_time
	)

	var segments: Array = motion_plan["segments"]

	print(
		"Spawned note on lane ",
		lane,
		". Spawn time: ",
		spawn_time,
		", Approach time: ",
		approach_time,
		", Hit time: ",
		hit_time,
		", Segment count: ",
		segments.size(),
		", Miss window: ",
		NoteJudge.BAD_WINDOW
	)


func get_lane_markers(lane: int) -> Dictionary:
	if spawn_points_root == null:
		push_error(
			"NoteSpawner: Spawn Points Root has not been assigned."
		)
		return {}

	if targets_root == null:
		push_error(
			"NoteSpawner: Targets Root has not been assigned."
		)
		return {}

	if lane < 0 or lane > 15:
		push_error(
			"NoteSpawner: Lane must be between 0 and 15."
		)
		return {}

	var spawn_name: String = "Spawn%02d" % lane
	var target_name: String = "Target%02d" % lane

	var spawn_marker := (
		spawn_points_root.get_node_or_null(
			spawn_name
		) as Marker3D
	)

	var target_marker := (
		targets_root.get_node_or_null(
			target_name
		) as Marker3D
	)

	if spawn_marker == null:
		push_error(
			"NoteSpawner: %s could not be found."
			% spawn_name
		)
		return {}

	if target_marker == null:
		push_error(
			"NoteSpawner: %s could not be found."
			% target_name
		)
		return {}

	return {
		"spawn_marker": spawn_marker,
		"target_marker": target_marker
	}
