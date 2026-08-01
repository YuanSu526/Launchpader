@tool
class_name HoldNote
extends Node3D


const MIN_BODY_LENGTH: float = 0.0001
const MIN_TRAVEL_LENGTH_SQUARED: float = 0.000001


var _meshes_are_isolated: bool = false


@export_category("Preview")

@export var preview_enabled: bool = true

@export var spawn_points_root: Node3D

@export var note_targets_root: Node3D

@export_range(0, 15, 1)
var lane_index: int = 0


@export_category("Progress")

# 整体移动量，同时加到 Head 和 Tail 上。
@export_range(-1.0, 1.0, 0.01)
var whole_progress_offset: float = 0.0

# Head 自己的基础 progress。
@export_range(-1.0, 2.0, 0.01)
var head_progress: float = 0.6

# Tail 自己的基础 progress。
@export_range(-1.0, 2.0, 0.01)
var tail_progress: float = 0.2


@export_category("Visual")

# Head 和 Tail 沿轨道方向的厚度。
@export_range(0.0, 1.0, 0.01)
var cap_thickness: float = 0.1


func _ready() -> void:
	_ensure_mesh_isolation()


func _process(_delta: float) -> void:
	if preview_enabled:
		_refresh_preview()


# 确保每一颗 Hold Note 都拥有独立的 Mesh。
# Body 长度变化不会影响其他 Hold Note 或原始场景。
# Material 仍然保持共享。
func _ensure_mesh_isolation() -> void:
	if _meshes_are_isolated:
		return

	var visual_paths: Array[NodePath] = [
		NodePath("HeadVisual"),
		NodePath("BodyVisual"),
		NodePath("TailVisual")
	]

	var visuals: Array[MeshInstance3D] = []

	# 三个 Visual 和对应 Mesh 必须全部存在，
	# 否则暂时不执行隔离，之后由 _refresh_preview() 重试。
	for visual_path: NodePath in visual_paths:
		var visual := (
			get_node_or_null(visual_path) as MeshInstance3D
		)

		if visual == null or visual.mesh == null:
			return

		visuals.append(visual)

	var isolated_meshes: Array[Mesh] = []

	for visual: MeshInstance3D in visuals:
		# duplicate(false)：
		# Mesh 本身独立，但内部 Material 继续共享。
		var isolated_mesh := (
			visual.mesh.duplicate(false) as Mesh
		)

		if isolated_mesh == null:
			return

		isolated_mesh.resource_local_to_scene = true
		isolated_meshes.append(isolated_mesh)

	# 所有 Mesh 都复制成功后，再统一替换。
	# 避免只隔离其中一部分。
	for index: int in range(visuals.size()):
		visuals[index].mesh = isolated_meshes[index]

	_meshes_are_isolated = true


func _refresh_preview() -> void:
	# 确保修改 Body Mesh 尺寸前已经完成隔离。
	_ensure_mesh_isolation()

	if not _meshes_are_isolated:
		return

	var head_visual := (
		get_node_or_null("HeadVisual") as MeshInstance3D
	)
	var body_visual := (
		get_node_or_null("BodyVisual") as MeshInstance3D
	)
	var tail_visual := (
		get_node_or_null("TailVisual") as MeshInstance3D
	)

	if (
		head_visual == null
		or body_visual == null
		or tail_visual == null
	):
		return

	if (
		spawn_points_root == null
		or note_targets_root == null
	):
		_hide_all_visuals(
			head_visual,
			body_visual,
			tail_visual
		)
		return

	if (
		lane_index < 0
		or lane_index >= spawn_points_root.get_child_count()
		or lane_index >= note_targets_root.get_child_count()
	):
		_hide_all_visuals(
			head_visual,
			body_visual,
			tail_visual
		)
		return

	var spawn_point := (
		spawn_points_root.get_child(lane_index) as Node3D
	)
	var target_point := (
		note_targets_root.get_child(lane_index) as Node3D
	)

	if spawn_point == null or target_point == null:
		_hide_all_visuals(
			head_visual,
			body_visual,
			tail_visual
		)
		return

	var spawn_position: Vector3 = spawn_point.global_position
	var target_position: Vector3 = target_point.global_position
	var travel_vector: Vector3 = (
		target_position - spawn_position
	)

	if (
		travel_vector.length_squared()
		<= MIN_TRAVEL_LENGTH_SQUARED
	):
		_hide_all_visuals(
			head_visual,
			body_visual,
			tail_visual
		)
		return

	var lane_direction: Vector3 = travel_vector.normalized()
	var lane_basis: Basis = _make_lane_basis(lane_direction)

	var current_head_progress: float = (
		head_progress + whole_progress_offset
	)
	var current_tail_progress: float = (
		tail_progress + whole_progress_offset
	)

	var head_position: Vector3 = (
		spawn_position
		+ travel_vector * current_head_progress
	)
	var tail_position: Vector3 = (
		spawn_position
		+ travel_vector * current_tail_progress
	)

	head_visual.global_transform = Transform3D(
		lane_basis,
		head_position
	)

	tail_visual.global_transform = Transform3D(
		lane_basis,
		tail_position
	)

	# Head 尚未进入可见范围时，整颗 Hold Note 不显示。
	if current_head_progress < 0.0:
		_hide_all_visuals(
			head_visual,
			body_visual,
			tail_visual
		)
		return

	head_visual.visible = true

	# progress = 0 可见；只有 progress < 0 隐藏。
	var tail_is_visible: bool = (
		current_tail_progress >= 0.0
	)
	tail_visual.visible = tail_is_visible

	# 正常 Hold Note 必须保证 Head 不落后于 Tail。
	if current_tail_progress > current_head_progress:
		body_visual.visible = false
		return

	var half_cap: float = cap_thickness * 0.5

	# Tail 可见时，Body 从 Tail 的内侧表面开始；
	# Tail 不可见时，Body 从 Spawn Point 开始，
	# 从而实现负 progress 裁切。
	var body_start: Vector3

	if tail_is_visible:
		body_start = (
			tail_position
			+ lane_direction * half_cap
		)
	else:
		body_start = spawn_position

	# Body 结束于 Head 的内侧表面。
	var body_end: Vector3 = (
		head_position
		- lane_direction * half_cap
	)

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

	# 只改变这颗 Hold Note 自己的 Body Mesh。
	# 不会影响其他 Hold Note 或原始场景。
	var body_size: Vector3 = body_box.size
	body_size.x = body_length
	body_box.size = body_size


func _make_lane_basis(
	lane_direction: Vector3
) -> Basis:
	var reference_up: Vector3 = Vector3.UP

	if abs(lane_direction.dot(reference_up)) > 0.999:
		reference_up = Vector3.FORWARD

	var z_axis: Vector3 = (
		lane_direction
		.cross(reference_up)
		.normalized()
	)
	var y_axis: Vector3 = (
		z_axis
		.cross(lane_direction)
		.normalized()
	)

	return Basis(
		lane_direction,
		y_axis,
		z_axis
	)


func _hide_all_visuals(
	head_visual: MeshInstance3D,
	body_visual: MeshInstance3D,
	tail_visual: MeshInstance3D
) -> void:
	head_visual.visible = false
	body_visual.visible = false
	tail_visual.visible = false
