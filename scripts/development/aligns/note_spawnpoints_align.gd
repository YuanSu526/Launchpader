@tool
extends Node3D

@export_category("References")

@export var targets_root: Node3D

@export_category("Spawn Position")

# Spawn点距离Target多远。
# 输入正数即可，脚本会沿Tunnel的负X方向放置。
@export var spawn_distance: float = 10.0

@export_tool_button("Align Spawn Points")
var align_button: Callable:
	get:
		return align_spawn_points


func align_spawn_points() -> void:
	if not is_inside_tree():
		return

	if targets_root == null:
		push_error("Targets Root has not been assigned.")
		return

	var tunnel: Node3D = get_parent() as Node3D

	if tunnel == null:
		push_error("NoteSpawnPoints must be a child of Tunnel.")
		return

	# Tunnel局部负X方向，转换为全局方向。
	# 即使以后Tunnel整体旋转，这个方向仍然正确。
	var tunnel_depth_direction: Vector3 = (
		tunnel.global_transform.basis.x.normalized()
	)

	for index: int in range(16):
		var target_name: String = "Target%02d" % index
		var spawn_name: String = "Spawn%02d" % index

		var target: Marker3D = (
			targets_root.get_node_or_null(target_name) as Marker3D
		)

		var spawn: Marker3D = (
			get_node_or_null(spawn_name) as Marker3D
		)

		if target == null:
			push_warning("%s could not be found." % target_name)
			continue

		if spawn == null:
			push_warning("%s could not be found." % spawn_name)
			continue

		spawn.global_position = (
			target.global_position
			+ tunnel_depth_direction * spawn_distance
		)

	print("Aligned 16 spawn points.")
