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

var is_chord_note: bool = false
var chord_indicator: MeshInstance3D

var approach_cue_controller: CellApproachCueController
var approach_cue_id: int = -1
var approach_cue_is_resolved: bool = false

var fade_material: StandardMaterial3D
var original_material_alpha: float = 1.0


func setup(
	new_gameplay_clock: GameplayClock,
	new_note_motion_controller: NoteMotionController,
	new_spawn_marker: Marker3D,
	new_target_marker: Marker3D,
	new_motion_plan: Dictionary,
	new_miss_window: float,
	new_lane: int,
	new_is_chord_note: bool = false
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

	spawn_position = new_spawn_marker.global_position
	target_position = new_target_marker.global_position

	travel_displacement = (
		spawn_position.distance_to(
			target_position
		)
	)

	if travel_displacement <= 0.0:
		push_error(
			(
				"MovingNote: Spawn and Target cannot "
				+ "be in the same position."
			)
		)
		return false

	if not new_note_motion_controller.validate_motion_plan(
		new_motion_plan
	):
		push_error(
			"MovingNote: Motion Plan is invalid."
		)
		return false

	var planned_travel_displacement: float = float(
		new_motion_plan["travel_displacement"]
	)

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

	if not _ensure_fade_material():
		return false

	gameplay_clock = new_gameplay_clock
	note_motion_controller = new_note_motion_controller

	motion_plan = new_motion_plan.duplicate(true)

	miss_window = new_miss_window
	lane = new_lane
	is_chord_note = new_is_chord_note

	if not _configure_chord_indicator():
		return false

	hit_time = float(
		motion_plan["hit_time"]
	)

	spawn_time = float(
		motion_plan["spawn_time"]
	)

	approach_time = (
		hit_time - spawn_time
	)

	was_judged = false
	is_active = false

	global_position = spawn_position
	is_active = true

	var current_time: float = (
		gameplay_clock.get_gameplay_time()
	)

	update_position()
	update_late_window_fade(current_time)
	return true


func _process(_delta: float) -> void:
	if not is_active or was_judged:
		return

	if gameplay_clock == null:
		return

	if not gameplay_clock.can_process_gameplay():
		return

	var current_time: float = (
		gameplay_clock.get_gameplay_time()
	)

	update_position()
	update_late_window_fade(current_time)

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

	# Spawn Point is the entrance to the visible tunnel.
	# Keep evaluating motion while hidden so a reversing note can
	# automatically become visible again when it returns to progress >= 0.
	visible = progress >= 0.0

	global_position = (
		spawn_position
		+ (
			target_position - spawn_position
		) * progress
	)


func update_late_window_fade(current_time: float) -> void:
	if fade_material == null:
		return

	var late_progress: float = clampf(
		(current_time - hit_time) / miss_window,
		0.0,
		1.0
	)

	# The note becomes transparent quickly after Hit Time, then slows down.
	var opacity_multiplier: float = pow(
		1.0 - late_progress,
		3.0
	)

	var color: Color = fade_material.albedo_color
	color.a = (
		original_material_alpha
		* opacity_multiplier
	)
	if not is_equal_approx(color.a, fade_material.albedo_color.a):
		fade_material.albedo_color = color

	if chord_indicator != null and is_chord_note:
		chord_indicator.set_instance_shader_parameter(
			"chord_opacity",
			opacity_multiplier
		)


func _ensure_fade_material() -> bool:
	if fade_material != null:
		return true

	if mesh == null:
		push_error("MovingNote: Mesh has not been assigned.")
		return false

	if mesh.get_surface_count() <= 0:
		push_error("MovingNote: Mesh does not contain a surface.")
		return false

	var source_material := (
		get_active_material(0) as StandardMaterial3D
	)

	if source_material == null:
		push_error(
			(
				"MovingNote: A StandardMaterial3D is required "
				+ "for the late-window fade effect."
			)
		)
		return false

	fade_material = (
		source_material.duplicate(false)
		as StandardMaterial3D
	)

	if fade_material == null:
		push_error("MovingNote: Failed to duplicate the material.")
		return false

	fade_material.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA
	)
	fade_material.resource_local_to_scene = true
	original_material_alpha = fade_material.albedo_color.a
	material_override = fade_material
	return true


func _configure_chord_indicator() -> bool:
	chord_indicator = (
		get_node_or_null("ChordIndicator") as MeshInstance3D
	)

	if chord_indicator == null:
		if is_chord_note:
			push_error(
				(
					"MovingNote: ChordIndicator is required "
					+ "for a Chord Note."
				)
			)
			return false

		return true

	chord_indicator.visible = is_chord_note

	if is_chord_note:
		chord_indicator.set_instance_shader_parameter(
			"chord_opacity",
			1.0
		)

	return true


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

	resolve_approach_cue(true)
	queue_free()


func bind_approach_cue(
	new_controller: CellApproachCueController,
	new_cue_id: int
) -> void:
	if new_controller == null or new_cue_id < 0:
		return

	approach_cue_controller = new_controller
	approach_cue_id = new_cue_id
	approach_cue_is_resolved = false


func resolve_approach_cue(use_fade: bool = true) -> void:
	if approach_cue_is_resolved or approach_cue_id < 0:
		return

	approach_cue_is_resolved = true

	if is_instance_valid(approach_cue_controller):
		approach_cue_controller.resolve_note(
			approach_cue_id,
			use_fade
		)


func _exit_tree() -> void:
	resolve_approach_cue(false)
