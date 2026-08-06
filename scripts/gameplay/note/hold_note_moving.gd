class_name HoldNoteMoving
extends Node3D


enum HoldState {
	APPROACHING,
	AWAITING_HEAD_INPUT,
	ACTIVE_HOLD,
	PENDING_RELEASE,
	COMPLETED,
	FAILED_PLAYBACK,
	DESPAWNED
}


const MIN_BODY_LENGTH: float = 0.0001
const MIN_TRAVEL_LENGTH_SQUARED: float = 0.000001
const RELEASE_GRACE_WINDOW: float = 0.01


@export_category("Visual")

# Head and Tail thickness along the lane direction.
@export_range(0.0, 1.0, 0.01)
var cap_thickness: float = 0.1

@export_range(0.0, 1.0, 0.05)
var failed_opacity_multiplier: float = 0.35


var gameplay_clock: GameplayClock
var note_motion_controller: NoteMotionController
var note_judge: Node

var spawn_marker: Marker3D
var target_marker: Marker3D

var head_motion_plan: Dictionary = {}
var tail_motion_plan: Dictionary = {}

var lane: int = -1
var hold_spawn_time: float = 0.0
var hit_time: float = 0.0
var end_time: float = 0.0

var state: HoldState = HoldState.APPROACHING
var is_runtime_active: bool = false
var head_is_locked: bool = false
var head_judgment: String = ""
var head_judgment_time: float = 0.0
var first_release_time: float = INF
var failure_reason: String = ""

var is_chord_note: bool = false
var chord_indicator: MeshInstance3D

var approach_cue_controller: CellApproachCueController
var approach_cue_id: int = -1
var approach_cue_is_resolved: bool = false

var _visuals_are_isolated: bool = false
var _failed_visual_is_applied: bool = false
var _isolated_materials: Array[StandardMaterial3D] = []
var _original_material_alphas: Array[float] = []


func _ready() -> void:
	_ensure_visual_isolation()


func _process(_delta: float) -> void:
	if not is_runtime_active:
		return

	_update_runtime()


# Runtime initialization entry point used by NoteSpawner.
# Head and Tail are evaluated immediately with the same Gameplay Time.
func setup(
	new_gameplay_clock: GameplayClock,
	new_note_motion_controller: NoteMotionController,
	new_note_judge: Node,
	new_spawn_marker: Marker3D,
	new_target_marker: Marker3D,
	new_head_motion_plan: Dictionary,
	new_tail_motion_plan: Dictionary,
	new_lane: int,
	new_is_chord_note: bool = false
) -> bool:
	if new_gameplay_clock == null:
		push_error("HoldNote: Gameplay Clock has not been assigned.")
		return false

	if new_note_motion_controller == null:
		push_error("HoldNote: Note Motion Controller has not been assigned.")
		return false

	if new_note_judge == null:
		push_error("HoldNote: Note Judge has not been assigned.")
		return false

	if new_spawn_marker == null or new_target_marker == null:
		push_error("HoldNote: Spawn and Target Markers are required.")
		return false

	if new_head_motion_plan.is_empty():
		push_error("HoldNote: Head Motion Plan cannot be empty.")
		return false

	if new_tail_motion_plan.is_empty():
		push_error("HoldNote: Tail Motion Plan cannot be empty.")
		return false

	if new_lane < 0 or new_lane > 15:
		push_error("HoldNote: Lane must be between 0 and 15.")
		return false

	var new_hit_time: float = float(new_head_motion_plan["hit_time"])
	var new_end_time: float = float(new_tail_motion_plan["hit_time"])
	var new_hold_spawn_time: float = float(
		new_head_motion_plan["spawn_time"]
	)
	var lane_travel_displacement: float = (
		new_spawn_marker.global_position.distance_to(
			new_target_marker.global_position
		)
	)

	if lane_travel_displacement <= 0.0:
		push_error("HoldNote: Spawn and Target cannot share a position.")
		return false

	var hold_motion_validator := HoldNoteMotionValidator.new(
		new_note_motion_controller
	)

	if not hold_motion_validator.validate_hold_motion_pair(
		new_head_motion_plan,
		new_tail_motion_plan,
		new_hold_spawn_time,
		new_hit_time,
		new_end_time,
		new_lane,
		false
	):
		push_error("HoldNote: Head/Tail Motion Plan pair is invalid.")
		return false

	if not is_equal_approx(
		float(new_head_motion_plan["travel_displacement"]),
		lane_travel_displacement
	):
		push_error("HoldNote: Head Motion Plan does not match the lane.")
		return false

	if not is_equal_approx(
		float(new_tail_motion_plan["travel_displacement"]),
		lane_travel_displacement
	):
		push_error("HoldNote: Tail Motion Plan does not match the lane.")
		return false

	gameplay_clock = new_gameplay_clock
	note_motion_controller = new_note_motion_controller
	note_judge = new_note_judge
	spawn_marker = new_spawn_marker
	target_marker = new_target_marker

	head_motion_plan = new_head_motion_plan.duplicate(true)
	tail_motion_plan = new_tail_motion_plan.duplicate(true)

	lane = new_lane
	hit_time = new_hit_time
	end_time = new_end_time
	hold_spawn_time = new_hold_spawn_time
	is_chord_note = new_is_chord_note

	if not _configure_chord_indicator():
		return false

	state = HoldState.APPROACHING
	is_runtime_active = true
	head_is_locked = false
	head_judgment = ""
	head_judgment_time = 0.0
	first_release_time = INF
	failure_reason = ""

	_ensure_visual_isolation()
	_update_runtime_at_time(gameplay_clock.get_gameplay_time())
	return true


func _update_runtime() -> void:
	if gameplay_clock == null or note_motion_controller == null:
		return

	if not gameplay_clock.can_process_gameplay():
		return

	_update_runtime_at_time(gameplay_clock.get_gameplay_time())


func _update_runtime_at_time(current_time: float) -> void:
	_update_state(current_time)
	_update_runtime_position(current_time)

	if current_time >= end_time or is_equal_approx(current_time, end_time):
		_despawn()


func _update_state(current_time: float) -> void:
	if state == HoldState.DESPAWNED:
		return

	if (
		state == HoldState.APPROACHING
		and (
			current_time >= hit_time
			or is_equal_approx(current_time, hit_time)
		)
	):
		head_is_locked = true
		state = HoldState.AWAITING_HEAD_INPUT

	if (
		state == HoldState.APPROACHING
		or state == HoldState.AWAITING_HEAD_INPUT
	):
		if current_time > hit_time + NoteJudge.BAD_WINDOW:
			head_judgment = "Miss"
			head_judgment_time = current_time
			resolve_approach_cue(true)
			enter_failed_playback("Head Miss")
		return

	if state == HoldState.ACTIVE_HOLD:
		if current_time >= end_time or is_equal_approx(current_time, end_time):
			state = HoldState.COMPLETED
			return

		if not _is_lane_pressed():
			handle_lane_released(current_time)
		return

	if state == HoldState.PENDING_RELEASE:
		if _is_lane_pressed():
			handle_lane_pressed(current_time)
		elif current_time - first_release_time > RELEASE_GRACE_WINDOW:
			enter_failed_playback("Release Grace expired")


func can_receive_head_judgment() -> bool:
	return (
		is_runtime_active
		and head_judgment.is_empty()
		and (
			state == HoldState.APPROACHING
			or state == HoldState.AWAITING_HEAD_INPUT
		)
	)


func register_head_judgment(
	judgment_name: String,
	judgment_time: float
) -> bool:
	if not can_receive_head_judgment():
		return false

	if (
		judgment_name != "Perfect"
		and judgment_name != "Accurate"
		and judgment_name != "Excellent"
		and judgment_name != "Bad"
	):
		return false

	head_judgment = judgment_name
	head_judgment_time = judgment_time
	resolve_approach_cue(true)
	snap_head_to_judgment_point()

	if judgment_name == "Bad":
		enter_failed_playback("Head Bad")
		return true

	state = HoldState.ACTIVE_HOLD
	return true


func snap_head_to_judgment_point() -> void:
	head_is_locked = true

	var head_visual := get_node_or_null("HeadVisual") as MeshInstance3D

	if head_visual == null or target_marker == null or spawn_marker == null:
		return

	var lane_direction: Vector3 = (
		target_marker.global_position - spawn_marker.global_position
	).normalized()
	head_visual.global_transform = Transform3D(
		_make_lane_basis(lane_direction),
		target_marker.global_position
	)


func handle_lane_pressed(press_time: float) -> void:
	if state != HoldState.PENDING_RELEASE:
		return

	if press_time - first_release_time <= RELEASE_GRACE_WINDOW:
		first_release_time = INF
		state = HoldState.ACTIVE_HOLD
		return

	enter_failed_playback("Release Grace expired")


func handle_lane_released(release_time: float) -> void:
	if state != HoldState.ACTIVE_HOLD:
		return

	first_release_time = release_time

	if (
		release_time >= end_time - NoteJudge.ACCURATE_WINDOW
		and release_time <= end_time
	):
		state = HoldState.COMPLETED
		return

	state = HoldState.PENDING_RELEASE


func enter_failed_playback(reason: String = "Hold failed") -> void:
	if (
		state == HoldState.FAILED_PLAYBACK
		or state == HoldState.DESPAWNED
	):
		return

	failure_reason = reason
	head_is_locked = true
	state = HoldState.FAILED_PLAYBACK
	set_failed_visual()


func set_failed_visual() -> void:
	if _failed_visual_is_applied:
		return

	_ensure_visual_isolation()

	if not _visuals_are_isolated:
		return

	for index: int in range(_isolated_materials.size()):
		var material: StandardMaterial3D = _isolated_materials[index]
		var failed_color: Color = material.albedo_color
		failed_color.a = (
			_original_material_alphas[index]
			* failed_opacity_multiplier
		)
		material.albedo_color = failed_color

	_set_chord_indicator_opacity(
		failed_opacity_multiplier
	)

	_failed_visual_is_applied = true


func _is_lane_pressed() -> bool:
	if note_judge == null or not note_judge.has_method("is_lane_pressed"):
		return false

	return bool(note_judge.call("is_lane_pressed", lane))


func _update_runtime_position(current_time: float) -> void:
	if spawn_marker == null or target_marker == null:
		return

	var current_head_progress: float = 1.0

	if not head_is_locked and current_time < hit_time:
		current_head_progress = note_motion_controller.get_hold_note_progress(
			head_motion_plan,
			current_time
		)

	var current_tail_progress: float = (
		note_motion_controller.get_hold_note_progress(
			tail_motion_plan,
			minf(current_time, end_time)
		)
	)

	if current_head_progress == INF or current_tail_progress == INF:
		_hide_all_visuals()
		return

	_apply_visuals(
		spawn_marker.global_position,
		target_marker.global_position,
		current_head_progress,
		current_tail_progress
	)


func _apply_visuals(
	spawn_position: Vector3,
	target_position: Vector3,
	current_head_progress: float,
	current_tail_progress: float
) -> void:
	_ensure_visual_isolation()

	if not _visuals_are_isolated:
		return

	var head_visual := get_node_or_null("HeadVisual") as MeshInstance3D
	var body_visual := get_node_or_null("BodyVisual") as MeshInstance3D
	var tail_visual := get_node_or_null("TailVisual") as MeshInstance3D

	if head_visual == null or body_visual == null or tail_visual == null:
		return

	var travel_vector: Vector3 = target_position - spawn_position

	if travel_vector.length_squared() <= MIN_TRAVEL_LENGTH_SQUARED:
		_hide_all_visuals()
		return

	var lane_direction: Vector3 = travel_vector.normalized()
	var lane_basis: Basis = _make_lane_basis(lane_direction)
	var head_position: Vector3 = (
		spawn_position + travel_vector * current_head_progress
	)
	var tail_position: Vector3 = (
		spawn_position + travel_vector * current_tail_progress
	)

	head_visual.global_transform = Transform3D(lane_basis, head_position)
	tail_visual.global_transform = Transform3D(lane_basis, tail_position)

	if current_head_progress < 0.0:
		_hide_all_visuals()
		return

	head_visual.visible = true

	# progress = 0 is visible. Only negative progress is clipped.
	var tail_is_visible: bool = current_tail_progress >= 0.0
	tail_visual.visible = tail_is_visible

	# Loading rejects crossing. Keep this runtime guard for corrupted data.
	if current_tail_progress > current_head_progress:
		body_visual.visible = false
		return

	var half_cap: float = cap_thickness * 0.5
	var body_start: Vector3

	if tail_is_visible:
		body_start = tail_position + lane_direction * half_cap
	else:
		body_start = spawn_position

	var body_end: Vector3 = head_position - lane_direction * half_cap
	var body_length: float = (
		body_end - body_start
	).dot(lane_direction)

	if body_length <= MIN_BODY_LENGTH:
		body_visual.visible = false
		return

	var body_box := body_visual.mesh as BoxMesh

	if body_box == null:
		body_visual.visible = false
		return

	body_visual.visible = true
	body_visual.global_transform = Transform3D(
		lane_basis,
		(body_start + body_end) * 0.5
	)

	var body_size: Vector3 = body_box.size
	body_size.x = body_length
	body_box.size = body_size


# Every Hold instance owns both Mesh dimensions and material opacity.
func _ensure_visual_isolation() -> void:
	if _visuals_are_isolated:
		return

	var visual_paths: Array[NodePath] = [
		NodePath("HeadVisual"),
		NodePath("BodyVisual"),
		NodePath("TailVisual")
	]
	var visuals: Array[MeshInstance3D] = []
	var isolated_meshes: Array[Mesh] = []
	var isolated_materials: Array[StandardMaterial3D] = []

	for visual_path: NodePath in visual_paths:
		var visual := get_node_or_null(visual_path) as MeshInstance3D

		if visual == null or visual.mesh == null:
			return

		var source_material := (
			visual.material_override as StandardMaterial3D
		)

		if source_material == null:
			push_error(
				"HoldNote: Every visual needs a StandardMaterial3D override."
			)
			return

		var isolated_mesh := visual.mesh.duplicate(false) as Mesh
		var isolated_material := (
			source_material.duplicate(false) as StandardMaterial3D
		)

		if isolated_mesh == null or isolated_material == null:
			return

		isolated_mesh.resource_local_to_scene = true
		isolated_material.resource_local_to_scene = true
		visuals.append(visual)
		isolated_meshes.append(isolated_mesh)
		isolated_materials.append(isolated_material)

	for index: int in range(visuals.size()):
		visuals[index].mesh = isolated_meshes[index]
		visuals[index].material_override = isolated_materials[index]

	_isolated_materials = isolated_materials
	_original_material_alphas.clear()

	for material: StandardMaterial3D in _isolated_materials:
		_original_material_alphas.append(material.albedo_color.a)

	_visuals_are_isolated = true


func _configure_chord_indicator() -> bool:
	chord_indicator = (
		get_node_or_null("HeadVisual/ChordIndicator")
		as MeshInstance3D
	)

	if chord_indicator == null:
		if is_chord_note:
			push_error(
				(
					"HoldNote: HeadVisual/ChordIndicator is required "
					+ "for a Chord Note."
				)
			)
			return false

		return true

	chord_indicator.visible = is_chord_note

	if is_chord_note:
		_set_chord_indicator_opacity(1.0)

	return true


func _set_chord_indicator_opacity(
	opacity_multiplier: float
) -> void:
	if chord_indicator == null or not is_chord_note:
		return

	chord_indicator.set_instance_shader_parameter(
		"chord_opacity",
		clampf(opacity_multiplier, 0.0, 1.0)
	)


func _make_lane_basis(lane_direction: Vector3) -> Basis:
	var reference_up: Vector3 = Vector3.UP

	if abs(lane_direction.dot(reference_up)) > 0.999:
		reference_up = Vector3.FORWARD

	var z_axis: Vector3 = lane_direction.cross(reference_up).normalized()
	var y_axis: Vector3 = z_axis.cross(lane_direction).normalized()

	return Basis(lane_direction, y_axis, z_axis)


func _hide_all_visuals() -> void:
	var head_visual := get_node_or_null("HeadVisual") as MeshInstance3D
	var body_visual := get_node_or_null("BodyVisual") as MeshInstance3D
	var tail_visual := get_node_or_null("TailVisual") as MeshInstance3D

	if head_visual != null:
		head_visual.visible = false

	if body_visual != null:
		body_visual.visible = false

	if tail_visual != null:
		tail_visual.visible = false


func _despawn() -> void:
	if state == HoldState.DESPAWNED:
		return

	state = HoldState.DESPAWNED
	is_runtime_active = false
	resolve_approach_cue(false)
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
