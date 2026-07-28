class_name NoteSpawner
extends Node

@export_category("References")
@export var gameplay_clock: GameplayClock
@export var notes_root: Node3D
@export var spawn_points_root: Node3D
@export var targets_root: Node3D

@export_category("Note")
@export var note_scene: PackedScene

@export_range(0.5, 18.0, 0.5)
var note_speed: float = 12.0

func _ready() -> void:
	if not validate_references():
		return


func validate_references() -> bool:
	if gameplay_clock == null:
		push_error("NoteSpawner: Gameplay Clock has not been assigned.")
		return false

	if notes_root == null:
		push_error("NoteSpawner: Notes Root has not been assigned.")
		return false

	if spawn_points_root == null:
		push_error("NoteSpawner: Spawn Points Root has not been assigned.")
		return false

	if targets_root == null:
		push_error("NoteSpawner: Targets Root has not been assigned.")
		return false

	if note_scene == null:
		push_error("NoteSpawner: Note Scene has not been assigned.")
		return false

	return true


func get_current_gameplay_time() -> float:
	if gameplay_clock == null:
		push_error("NoteSpawner: Gameplay Clock has not been assigned.")
		return 0.0

	return gameplay_clock.get_gameplay_time()

func get_approach_time(lane: int) -> float:
	if spawn_points_root == null:
		push_error("NoteSpawner: Spawn Points Root has not been assigned.")
		return 0.0

	if targets_root == null:
		push_error("NoteSpawner: Targets Root has not been assigned.")
		return 0.0

	if note_speed <= 0.0:
		push_error("NoteSpawner: Note Speed must be greater than 0.")
		return 0.0

	if lane < 0 or lane > 15:
		push_error("NoteSpawner: Lane must be between 0 and 15.")
		return 0.0

	var spawn_name: String = "Spawn%02d" % lane
	var target_name: String = "Target%02d" % lane

	var spawn_marker := (
		spawn_points_root.get_node_or_null(spawn_name) as Marker3D
	)

	var target_marker := (
		targets_root.get_node_or_null(target_name) as Marker3D
	)

	if spawn_marker == null:
		push_error("%s could not be found." % spawn_name)
		return 0.0

	if target_marker == null:
		push_error("%s could not be found." % target_name)
		return 0.0

	var approach_distance: float = (
		spawn_marker.global_position.distance_to(
			target_marker.global_position
		)
	)

	return approach_distance / note_speed

func spawn_note(lane: int) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if note_speed <= 0.0:
		push_error("NoteSpawner: Note Speed must be greater than 0.")
		return

	if lane < 0 or lane > 15:
		push_error("NoteSpawner: Lane must be between 0 and 15.")
		return

	var spawn_name: String = "Spawn%02d" % lane
	var target_name: String = "Target%02d" % lane

	var spawn_marker := (
		spawn_points_root.get_node_or_null(spawn_name) as Marker3D
	)
	var target_marker := (
		targets_root.get_node_or_null(target_name) as Marker3D
	)

	if spawn_marker == null:
		push_error("%s could not be found." % spawn_name)
		return

	if target_marker == null:
		push_error("%s could not be found." % target_name)
		return

	var approach_distance: float = (
		spawn_marker.global_position.distance_to(
			target_marker.global_position
		)
	)
	var approach_time: float = approach_distance / note_speed
	var hit_time: float = get_current_gameplay_time() + approach_time

	spawn_note_at_hit_time(lane, hit_time)


func spawn_note_at_hit_time(lane: int, hit_time: float) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if note_speed <= 0.0:
		push_error("NoteSpawner: Note Speed must be greater than 0.")
		return

	if lane < 0 or lane > 15:
		push_error("NoteSpawner: Lane must be between 0 and 15.")
		return
		
	if hit_time < 0.0:
		push_error("NoteSpawner: Hit time cannot be negative.")
		return
		
	var current_time: float = get_current_gameplay_time()
		
	if current_time > hit_time + NoteJudge.BAD_WINDOW:
		push_warning(
			"NoteSpawner: Refused to spawn an expired note. "
			+ "Lane: %d, Hit time: %.3f, Current time: %.3f"
			% [lane, hit_time, current_time]
		)
		return

	var spawn_name: String = "Spawn%02d" % lane
	var target_name: String = "Target%02d" % lane

	var spawn_marker := (
		spawn_points_root.get_node_or_null(spawn_name) as Marker3D
	)
	var target_marker := (
		targets_root.get_node_or_null(target_name) as Marker3D
	)

	if spawn_marker == null:
		push_error("%s could not be found." % spawn_name)
		return

	if target_marker == null:
		push_error("%s could not be found." % target_name)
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
		spawn_marker,
		target_marker,
		note_speed,
		NoteJudge.BAD_WINDOW,
		lane,
		hit_time
	)

	if not setup_succeeded:
		note.queue_free()
		return

	print(
		"Spawned note on lane ", lane,
		". Spawn time: ", note.spawn_time,
		", Approach time: ", note.approach_time,
		", Hit time: ", hit_time,
		", Miss window: ", NoteJudge.BAD_WINDOW
	)
