@tool
extends Node3D

@export_category("References")

@export var cells_root: Node3D

@export_category("Target Position")

# Target相对于Cell向隧道深处偏移的距离。
# 你的隧道沿负X方向延伸，所以这里默认是负数。
@export var depth_offset_x: float = -0.06

@export_tool_button("Align Targets to Cells")
var align_button: Callable = align_targets


func align_targets() -> void:
	if not is_inside_tree():
		return

	if cells_root == null:
		push_error("Cells Root has not been assigned.")
		return

	for index: int in range(16):
		var cell_name: String = "Cell%02d" % index
		var target_name: String = "Target%02d" % index

		var cell: Node3D = cells_root.get_node_or_null(cell_name) as Node3D
		var target: Marker3D = get_node_or_null(target_name) as Marker3D

		if cell == null:
			push_warning("%s could not be found." % cell_name)
			continue

		if target == null:
			push_warning("%s could not be found." % target_name)
			continue

		# 使用全局坐标，避免Cells和NoteTargets处于不同父节点时出错。
		target.global_position = (
			cell.global_position
			+ Vector3(depth_offset_x, 0.0, 0.0)
		)
