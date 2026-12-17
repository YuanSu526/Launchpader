class_name NoteSpawner
extends Node


@export_category("References")
@export var gameplay_clock: GameplayClock
@export var note_motion_controller: NoteMotionController
@export var note_judge: NoteJudge
@export var notes_root: Node3D
@export var spawn_points_root: Node3D
@export var targets_root: Node3D

@export_category("Note")
@export var note_scene: PackedScene
@export var hold_note_scene: PackedScene
@export_range(-1.0, 1.0, 0.05) var center_note_darkening: float = -0.25


func _lane_darkening(lane: int) -> float:
	return center_note_darkening if lane in [5, 6, 9, 10] else 0.0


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

	if note_judge == null:
		push_error(
			"NoteSpawner: Note Judge has not been assigned."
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

	if hold_note_scene == null:
		push_error(
			"NoteSpawner: Hold Note Scene has not been assigned."
		)
		return false

	return true


func clear_notes() -> void:
	if notes_root == null:
		return
	for child: Node in notes_root.get_children():
		if child is MovingNote or child is HoldNoteMoving:
			notes_root.remove_child(child)
			child.queue_free()


func get_current_gameplay_time() -> float:
	if gameplay_clock == null:
		push_error(
			"NoteSpawner: Gameplay Clock has not been assigned."
		)
		return 0.0

	return gameplay_clock.get_gameplay_time()


func get_travel_displacement(
	lane: int
) -> float:
	var lane_markers: Dictionary = get_lane_markers(
		lane
	)

	if lane_markers.is_empty():
		return 0.0

	var spawn_marker: Marker3D = (
		lane_markers["spawn_marker"]
	)

	var target_marker: Marker3D = (
		lane_markers["target_marker"]
	)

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
		return 0.0

	return travel_displacement


# Runtime entry point. ChartPlayer passes a fully compiled Motion Plan.
# NoteSpawner does not parse Anchors or authored speed_scale Segments.
func spawn_note_from_motion_plan(
	lane: int,
	motion_plan: Dictionary,
	is_chord_note: bool = false,
	note_id: String = ""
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

	if motion_plan.is_empty():
		push_error(
			"NoteSpawner: Motion Plan cannot be empty."
		)
		return

	var lane_markers: Dictionary = get_lane_markers(
		lane
	)

	if lane_markers.is_empty():
		return

	var spawn_marker: Marker3D = (
		lane_markers["spawn_marker"]
	)

	var target_marker: Marker3D = (
		lane_markers["target_marker"]
	)

	var travel_displacement: float = (
		get_travel_displacement(lane)
	)

	if travel_displacement <= 0.0:
		return

	# Validate the runtime structure before reading required keys.
	if not note_motion_controller.validate_motion_plan(
		motion_plan
	):
		push_error(
			"NoteSpawner: Motion Plan is invalid."
		)
		return

	var hit_time: float = float(
		motion_plan["hit_time"]
	)

	# This repeats structural validation and also checks lane consistency.
	if not note_motion_controller.validate_motion_plan_for_note(
		motion_plan,
		hit_time,
		travel_displacement
	):
		push_error(
			(
				"NoteSpawner: Motion Plan does not match "
				+ "the requested lane."
			)
		)
		return

	var current_time: float = (
		get_current_gameplay_time()
	)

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

	var note := note_scene.instantiate() as MovingNote

	if note == null:
		push_error(
			(
				"NoteSpawner: Note scene root must use "
				+ "the MovingNote script."
			)
		)
		return

	note.note_id = note_id
	note.result.connect(note_judge.report_result)
	notes_root.add_child(note)

	var setup_succeeded: bool = note.setup(
		gameplay_clock,
		note_motion_controller,
		spawn_marker,
		target_marker,
		motion_plan,
		NoteJudge.BAD_WINDOW,
		lane,
		is_chord_note,
		_lane_darkening(lane)
	)

	if not setup_succeeded:
		note.queue_free()
		return

	var spawn_time: float = float(
		motion_plan["spawn_time"]
	)

	var segments: Array = motion_plan["segments"]
	var teleports: Array = motion_plan.get("teleports", [])

	print(
		"Spawned note on lane ",
		lane,
		". Spawn time: ",
		spawn_time,
		", Approach time: ",
		hit_time - spawn_time,
		", Hit time: ",
		hit_time,
		", Segment count: ",
		segments.size(),
		", Teleport count: ",
		teleports.size(),
		", Miss window: ",
		NoteJudge.BAD_WINDOW,
		", Chord indicator: ",
		is_chord_note
	)


# Runtime entry point for a compiled default or custom-motion Hold Event.
# Both endpoints belong to one HoldNote instance and begin evaluation with the
# same current Gameplay Time. hold_spawn_time is Head's spawn_time.
func spawn_hold_note_from_motion_plans(
	lane: int,
	head_motion_plan: Dictionary,
	tail_motion_plan: Dictionary,
	is_chord_note: bool = false,
	note_id: String = ""
) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if lane < 0 or lane > 15:
		push_error(
			"NoteSpawner: Hold lane must be between 0 and 15."
		)
		return

	if head_motion_plan.is_empty() or tail_motion_plan.is_empty():
		push_error(
			"NoteSpawner: Hold Motion Plans cannot be empty."
		)
		return

	var lane_markers: Dictionary = get_lane_markers(lane)

	if lane_markers.is_empty():
		return

	var spawn_marker: Marker3D = lane_markers["spawn_marker"]
	var target_marker: Marker3D = lane_markers["target_marker"]
	var travel_displacement: float = get_travel_displacement(lane)

	if travel_displacement <= 0.0:
		return

	if not note_motion_controller.validate_motion_plan(
		head_motion_plan
	):
		push_error("NoteSpawner: Head Motion Plan is invalid.")
		return

	if not note_motion_controller.validate_motion_plan(
		tail_motion_plan
	):
		push_error("NoteSpawner: Tail Motion Plan is invalid.")
		return

	var hit_time: float = float(head_motion_plan["hit_time"])
	var end_time: float = float(tail_motion_plan["hit_time"])

	if end_time <= hit_time:
		push_error(
			"NoteSpawner: Hold End Time must be later than Hit Time."
		)
		return

	if not note_motion_controller.validate_motion_plan_for_note(
		head_motion_plan,
		hit_time,
		travel_displacement
	):
		push_error(
			"NoteSpawner: Head Motion Plan does not match the lane."
		)
		return

	if not note_motion_controller.validate_motion_plan_for_note(
		tail_motion_plan,
		end_time,
		travel_displacement
	):
		push_error(
			"NoteSpawner: Tail Motion Plan does not match the lane."
		)
		return

	var current_time: float = get_current_gameplay_time()

	if current_time >= end_time:
		push_warning(
			(
				"NoteSpawner: Refused to spawn an expired Hold Note. "
				+ "Lane: %d, End time: %.3f, Current time: %.3f"
			)
			% [lane, end_time, current_time]
		)
		return

	var hold_note := hold_note_scene.instantiate() as HoldNoteMoving

	if hold_note == null:
		push_error(
			(
				"NoteSpawner: Hold Note scene root must use "
				+ "the HoldNoteMoving script."
			)
		)
		return

	hold_note.note_id = note_id
	hold_note.result.connect(note_judge.report_result)
	notes_root.add_child(hold_note)

	var setup_succeeded: bool = hold_note.setup(
		gameplay_clock,
		note_motion_controller,
		note_judge,
		spawn_marker,
		target_marker,
		head_motion_plan,
		tail_motion_plan,
		lane,
		is_chord_note,
		_lane_darkening(lane)
	)

	if not setup_succeeded:
		hold_note.queue_free()
		return

	print(
		"Spawned Hold Note on lane ",
		lane,
		". Hold spawn time: ",
		head_motion_plan["spawn_time"],
		", Hit time: ",
		hit_time,
		", End time: ",
		end_time,
		", Chord indicator: ",
		is_chord_note
	)


func get_lane_markers(
	lane: int
) -> Dictionary:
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

	var spawn_name: String = (
		"Spawn%02d" % lane
	)

	var target_name: String = (
		"Target%02d" % lane
	)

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
