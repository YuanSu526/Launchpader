@tool
class_name CellApproachCueGenerator
extends Node3D


enum CuePlane {
	AUTO,
	XY,
	XZ,
	YZ,
}


const GENERATED_META: StringName = &"approach_cue_generated"
const LANE_INDEX_META: StringName = &"lane_index"
const MIN_SIZE: float = 0.0001


@export_category("Source")

## The node containing Cell00 ... Cell15.
@export var cells_root: Node3D

## Only Node3D children whose names begin with this text are used.
@export var cell_name_prefix: String = "Cell"

@export_range(1, 64, 1)
var expected_cell_count: int = 16

@export_range(1, 16, 1)
var column_count: int = 4

@export_range(1, 16, 1)
var row_count: int = 4

## Maximum world-space coordinate difference for Cells in one row/column.
@export_range(0.0001, 1.0, 0.0001)
var alignment_tolerance: float = 0.01


@export_category("Cue Geometry")

## AUTO treats the thinnest Cell mesh axis as the depth axis.
@export var cue_plane: CuePlane = CuePlane.AUTO

## Each Cue extends this fraction of the neighbouring gap from its Cell edge.
## Keep this at 0.5 so adjacent Cues meet at the gap midpoint without overlap.
@export_range(0.01, 0.5, 0.01)
var gap_share: float = 0.5

## Used outside the grid, where there is no neighbouring Cell gap to measure.
## 1.0 makes the outer Cue width equal to half of the average internal gap.
@export_range(0.0, 2.0, 0.01)
var outer_width_scale: float = 1.0

## Signed distance from the selected Cell front face.
## Use a small positive value to place Cues just in front of the Cells.
@export_range(-0.1, 0.1, 0.0005)
var surface_offset_from_cell_front: float = 0.002

## Select which local face of the Cell points toward the player.
@export_enum("Negative:-1", "Positive:1")
var front_side: int = 1


@export_category("Appearance")

## A separate copy of this material is assigned to every generated Cue.
@export var cue_material: Material

@export var default_cue_color: Color = Color(0.45, 0.86, 1.0, 0.32)

@export_range(0.0, 16.0, 0.1)
var default_emission_energy: float = 2.5

## Keeps all generated Cues visible while arranging the scene.
@export var preview_cues_in_editor: bool = true

## Runtime control should reveal only the Cue lanes that are approaching.
@export var hide_cues_on_runtime_start: bool = true


@export_category("Editor Generation")

## Watches Cell transforms and geometry while editing the scene.
@export var live_update_in_editor: bool = true

## Press this button to force a rebuild.
@export_tool_button("Rebuild Cues")
var rebuild_cues: Callable = _queue_rebuild

## Generated children are normally saved in the scene.
@export var generate_at_runtime: bool = false


var _rebuild_queued: bool = false
var _last_source_signature: int = 0


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(true)
		_queue_rebuild()
	else:
		if generate_at_runtime:
			_rebuild_cues()
		if hide_cues_on_runtime_start:
			set_all_cues_visible(false)


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() or not live_update_in_editor:
		return

	var current_signature: int = _compute_source_signature()
	if current_signature != _last_source_signature:
		_last_source_signature = current_signature
		_queue_rebuild()


## Returns Cue00 ... Cue15 by lane index, or null when it does not exist.
func get_cue(lane_index: int) -> MeshInstance3D:
	var cue_name: StringName = StringName("Cue%02d" % lane_index)
	return get_node_or_null(NodePath(cue_name)) as MeshInstance3D


func set_cue_visible(lane_index: int, is_visible: bool) -> void:
	var cue: MeshInstance3D = get_cue(lane_index)
	if cue != null:
		cue.visible = is_visible


func set_all_cues_visible(is_visible: bool) -> void:
	for child in get_children():
		if child is MeshInstance3D and child.has_meta(GENERATED_META):
			(child as MeshInstance3D).visible = is_visible


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return

	_rebuild_queued = true
	call_deferred("_rebuild_cues")


func _rebuild_cues() -> void:
	_rebuild_queued = false
	_clear_generated_cues()

	if not is_instance_valid(cells_root):
		return

	var cell_records: Array[Dictionary] = _collect_cell_records()
	var expected_grid_count: int = column_count * row_count
	if cell_records.size() != expected_cell_count:
		push_warning(
			"CellApproachCueGenerator expected %d Cells, but found %d."
			% [expected_cell_count, cell_records.size()]
		)
	if cell_records.size() != expected_grid_count:
		push_warning(
			(
				"CellApproachCueGenerator needs %d Cells for a %d x %d grid."
				+ " Found %d."
			)
			% [expected_grid_count, column_count, row_count, cell_records.size()]
		)
		return

	var first_mesh: MeshInstance3D = cell_records[0]["mesh"]
	var first_size: Vector3 = _get_physical_mesh_size(first_mesh)
	var plane_axes: Vector3i = _get_plane_axes(first_size)
	var u_axis_index: int = plane_axes.x
	var v_axis_index: int = plane_axes.y
	var depth_axis_index: int = plane_axes.z

	var reference_basis: Basis = first_mesh.global_transform.basis.orthonormalized()
	var reference_origin: Vector3 = _get_mesh_world_center(first_mesh)
	var reference_inverse: Basis = reference_basis.inverse()
	var u_centers: Array[float] = []
	var v_centers: Array[float] = []

	for record in cell_records:
		var cell_mesh: MeshInstance3D = record["mesh"]
		var physical_size: Vector3 = _get_physical_mesh_size(cell_mesh)
		var center_in_reference: Vector3 = (
			reference_inverse
			* (_get_mesh_world_center(cell_mesh) - reference_origin)
		)
		record["physical_size"] = physical_size
		record["center_u"] = center_in_reference[u_axis_index]
		record["center_v"] = center_in_reference[v_axis_index]
		record["u_min"] = (
			float(record["center_u"])
			- physical_size[u_axis_index] * 0.5
		)
		record["u_max"] = (
			float(record["center_u"])
			+ physical_size[u_axis_index] * 0.5
		)
		record["v_min"] = (
			float(record["center_v"])
			- physical_size[v_axis_index] * 0.5
		)
		record["v_max"] = (
			float(record["center_v"])
			+ physical_size[v_axis_index] * 0.5
		)
		u_centers.append(float(record["center_u"]))
		v_centers.append(float(record["center_v"]))

	var column_centers: Array[float] = _cluster_coordinates(u_centers)
	var row_centers: Array[float] = _cluster_coordinates(v_centers)
	if column_centers.size() != column_count or row_centers.size() != row_count:
		push_warning(
			(
				"CellApproachCueGenerator found %d columns and %d rows; "
				+ "expected %d x %d. Check Cue Plane and Alignment Tolerance."
			)
			% [
				column_centers.size(),
				row_centers.size(),
				column_count,
				row_count,
			]
		)
		return

	var column_edges: Array[Vector2] = _calculate_axis_edges(
		cell_records,
		column_centers,
		"center_u",
		"u_min",
		"u_max"
	)
	var row_edges: Array[Vector2] = _calculate_axis_edges(
		cell_records,
		row_centers,
		"center_v",
		"v_min",
		"v_max"
	)
	var average_u_gap: float = _get_average_gap(column_edges)
	var average_v_gap: float = _get_average_gap(row_edges)

	for record in cell_records:
		var column_index: int = _find_coordinate_index(
			column_centers,
			float(record["center_u"])
		)
		var row_index: int = _find_coordinate_index(
			row_centers,
			float(record["center_v"])
		)
		if column_index < 0 or row_index < 0:
			continue

		var left_width: float = _get_side_width(
			column_edges,
			column_index,
			false,
			average_u_gap
		)
		var right_width: float = _get_side_width(
			column_edges,
			column_index,
			true,
			average_u_gap
		)
		var bottom_width: float = _get_side_width(
			row_edges,
			row_index,
			false,
			average_v_gap
		)
		var top_width: float = _get_side_width(
			row_edges,
			row_index,
			true,
			average_v_gap
		)

		_create_cue_for_cell(
			record,
			plane_axes,
			left_width,
			right_width,
			bottom_width,
			top_width
		)

	_last_source_signature = _compute_source_signature()


func _collect_cell_records() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_instance_valid(cells_root):
		return result

	for child in cells_root.get_children():
		if not (child is Node3D):
			continue
		if not String(child.name).begins_with(cell_name_prefix):
			continue

		var cell_mesh: MeshInstance3D = _find_first_mesh_instance(child)
		if cell_mesh == null or cell_mesh.mesh == null:
			push_warning(
				"Could not find a MeshInstance3D under %s." % child.name
			)
			continue

		result.append({
			"cell": child as Node3D,
			"mesh": cell_mesh,
		})

	result.sort_custom(_sort_records_by_cell_name)
	return result


func _sort_records_by_cell_name(a: Dictionary, b: Dictionary) -> bool:
	return (
		String((a["cell"] as Node3D).name).naturalnocasecmp_to(
			String((b["cell"] as Node3D).name)
		)
		< 0
	)


func _create_cue_for_cell(
	record: Dictionary,
	plane_axes: Vector3i,
	left_width: float,
	right_width: float,
	bottom_width: float,
	top_width: float
) -> void:
	var cell_mesh: MeshInstance3D = record["mesh"]
	var physical_size: Vector3 = record["physical_size"]
	var u_axis_index: int = plane_axes.x
	var v_axis_index: int = plane_axes.y
	var depth_axis_index: int = plane_axes.z
	var inner_u: float = maxf(physical_size[u_axis_index], MIN_SIZE)
	var inner_v: float = maxf(physical_size[v_axis_index], MIN_SIZE)
	var orientation: Basis = cell_mesh.global_transform.basis.orthonormalized()
	var center_world: Vector3 = _get_mesh_world_center(cell_mesh)
	var lane_index: int = _extract_lane_index(
		String((record["cell"] as Node3D).name)
	)

	var cue_mesh: ArrayMesh = _build_hollow_cue_mesh(
		u_axis_index,
		v_axis_index,
		depth_axis_index,
		inner_u,
		inner_v,
		left_width,
		right_width,
		bottom_width,
		top_width,
		physical_size[depth_axis_index]
	)
	var unique_material: Material = _create_unique_material()
	cue_mesh.surface_set_material(0, unique_material)

	var cue: MeshInstance3D = MeshInstance3D.new()
	cue.name = "Cue%02d" % lane_index
	cue.mesh = cue_mesh
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cue.set_meta(GENERATED_META, true)
	cue.set_meta(LANE_INDEX_META, lane_index)
	cue.set_meta(&"source_cell", String((record["cell"] as Node3D).name))
	add_child(cue)
	cue.global_transform = Transform3D(orientation, center_world)
	cue.visible = preview_cues_in_editor if Engine.is_editor_hint() else true
	_set_scene_owner(cue)


func _build_hollow_cue_mesh(
	u_axis_index: int,
	v_axis_index: int,
	depth_axis_index: int,
	inner_u: float,
	inner_v: float,
	left_width: float,
	right_width: float,
	bottom_width: float,
	top_width: float,
	cell_depth: float
) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	var u_inner_min: float = -inner_u * 0.5
	var u_inner_max: float = inner_u * 0.5
	var v_inner_min: float = -inner_v * 0.5
	var v_inner_max: float = inner_v * 0.5
	var u_outer_min: float = u_inner_min - left_width
	var u_outer_max: float = u_inner_max + right_width
	var v_outer_min: float = v_inner_min - bottom_width
	var v_outer_max: float = v_inner_max + top_width
	var depth_position: float = (
		cell_depth * 0.5 + surface_offset_from_cell_front
	) * float(front_side)
	var desired_normal: Vector3 = Vector3.ZERO
	desired_normal[depth_axis_index] = float(front_side)

	# Top and bottom own the four corners. Left and right fill only the opening
	# height, so no point of this transparent Cue is drawn twice.
	_append_local_quad(
		vertices,
		normals,
		uvs,
		indices,
		u_axis_index,
		v_axis_index,
		depth_axis_index,
		u_outer_min,
		u_outer_max,
		v_inner_max,
		v_outer_max,
		depth_position,
		desired_normal
	)
	_append_local_quad(
		vertices,
		normals,
		uvs,
		indices,
		u_axis_index,
		v_axis_index,
		depth_axis_index,
		u_outer_min,
		u_outer_max,
		v_outer_min,
		v_inner_min,
		depth_position,
		desired_normal
	)
	_append_local_quad(
		vertices,
		normals,
		uvs,
		indices,
		u_axis_index,
		v_axis_index,
		depth_axis_index,
		u_outer_min,
		u_inner_min,
		v_inner_min,
		v_inner_max,
		depth_position,
		desired_normal
	)
	_append_local_quad(
		vertices,
		normals,
		uvs,
		indices,
		u_axis_index,
		v_axis_index,
		depth_axis_index,
		u_inner_max,
		u_outer_max,
		v_inner_min,
		v_inner_max,
		depth_position,
		desired_normal
	)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var generated_mesh: ArrayMesh = ArrayMesh.new()
	generated_mesh.resource_name = "CellApproachCueMesh"
	generated_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return generated_mesh


func _append_local_quad(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	u_axis_index: int,
	v_axis_index: int,
	depth_axis_index: int,
	u_min: float,
	u_max: float,
	v_min: float,
	v_max: float,
	depth_position: float,
	desired_normal: Vector3
) -> void:
	if u_max - u_min < MIN_SIZE or v_max - v_min < MIN_SIZE:
		return

	var points: Array[Vector3] = [
		_axis_vector(
			u_axis_index,
			v_axis_index,
			depth_axis_index,
			u_min,
			v_min,
			depth_position
		),
		_axis_vector(
			u_axis_index,
			v_axis_index,
			depth_axis_index,
			u_max,
			v_min,
			depth_position
		),
		_axis_vector(
			u_axis_index,
			v_axis_index,
			depth_axis_index,
			u_max,
			v_max,
			depth_position
		),
		_axis_vector(
			u_axis_index,
			v_axis_index,
			depth_axis_index,
			u_min,
			v_max,
			depth_position
		),
	]
	var base_index: int = vertices.size()
	for point in points:
		vertices.append(point)
		normals.append(desired_normal)

	uvs.append_array(PackedVector2Array([
		Vector2(0.0, 1.0),
		Vector2(1.0, 1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, 0.0),
	]))

	var natural_normal: Vector3 = Vector3.ZERO
	var u_axis: Vector3 = Vector3.ZERO
	var v_axis: Vector3 = Vector3.ZERO
	u_axis[u_axis_index] = 1.0
	v_axis[v_axis_index] = 1.0
	natural_normal = u_axis.cross(v_axis).normalized()
	if natural_normal.dot(desired_normal) >= 0.0:
		indices.append_array(PackedInt32Array([
			base_index,
			base_index + 1,
			base_index + 2,
			base_index,
			base_index + 2,
			base_index + 3,
		]))
	else:
		indices.append_array(PackedInt32Array([
			base_index,
			base_index + 2,
			base_index + 1,
			base_index,
			base_index + 3,
			base_index + 2,
		]))


func _get_side_width(
	edges: Array[Vector2],
	axis_index: int,
	positive_side: bool,
	average_gap: float
) -> float:
	var has_neighbour: bool = (
		axis_index < edges.size() - 1 if positive_side else axis_index > 0
	)
	if not has_neighbour:
		return maxf(average_gap * gap_share * outer_width_scale, MIN_SIZE)

	var gap: float
	if positive_side:
		gap = edges[axis_index + 1].x - edges[axis_index].y
	else:
		gap = edges[axis_index].x - edges[axis_index - 1].y
	return maxf(gap * gap_share, MIN_SIZE)


func _calculate_axis_edges(
	records: Array[Dictionary],
	axis_centers: Array[float],
	center_key: String,
	minimum_key: String,
	maximum_key: String
) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for axis_center in axis_centers:
		var minimum_total: float = 0.0
		var maximum_total: float = 0.0
		var match_count: int = 0
		for record in records:
			if absf(float(record[center_key]) - axis_center) > alignment_tolerance:
				continue
			minimum_total += float(record[minimum_key])
			maximum_total += float(record[maximum_key])
			match_count += 1
		if match_count > 0:
			result.append(Vector2(
				minimum_total / float(match_count),
				maximum_total / float(match_count)
			))
	return result


func _cluster_coordinates(values: Array[float]) -> Array[float]:
	var sorted_values: Array[float] = values.duplicate()
	sorted_values.sort()
	var clusters: Array = []
	for value in sorted_values:
		if clusters.is_empty():
			clusters.append([value])
			continue
		var current_cluster: Array = clusters[clusters.size() - 1]
		if absf(value - _average_values(current_cluster)) <= alignment_tolerance:
			current_cluster.append(value)
		else:
			clusters.append([value])

	var result: Array[float] = []
	for cluster in clusters:
		result.append(_average_values(cluster))
	return result


func _find_coordinate_index(
	coordinates: Array[float],
	value: float
) -> int:
	for index in range(coordinates.size()):
		if absf(coordinates[index] - value) <= alignment_tolerance:
			return index
	return -1


func _get_average_gap(edges: Array[Vector2]) -> float:
	if edges.size() < 2:
		return 0.0
	var total: float = 0.0
	for index in range(edges.size() - 1):
		total += maxf(edges[index + 1].x - edges[index].y, 0.0)
	return total / float(edges.size() - 1)


func _get_physical_mesh_size(mesh_instance: MeshInstance3D) -> Vector3:
	var mesh_aabb: AABB = mesh_instance.get_aabb()
	var source_basis: Basis = mesh_instance.global_transform.basis
	var axis_scale: Vector3 = Vector3(
		source_basis.x.length(),
		source_basis.y.length(),
		source_basis.z.length()
	)
	return Vector3(
		mesh_aabb.size.x * axis_scale.x,
		mesh_aabb.size.y * axis_scale.y,
		mesh_aabb.size.z * axis_scale.z
	)


func _get_mesh_world_center(mesh_instance: MeshInstance3D) -> Vector3:
	return mesh_instance.global_transform * mesh_instance.get_aabb().get_center()


func _get_plane_axes(physical_size: Vector3) -> Vector3i:
	match cue_plane:
		CuePlane.XY:
			return Vector3i(0, 1, 2)
		CuePlane.XZ:
			return Vector3i(0, 2, 1)
		CuePlane.YZ:
			return Vector3i(1, 2, 0)

	var depth_axis: int = 0
	if physical_size.y < physical_size[depth_axis]:
		depth_axis = 1
	if physical_size.z < physical_size[depth_axis]:
		depth_axis = 2
	match depth_axis:
		0:
			return Vector3i(1, 2, 0)
		1:
			return Vector3i(0, 2, 1)
		_:
			return Vector3i(0, 1, 2)


func _axis_vector(
	u_axis_index: int,
	v_axis_index: int,
	depth_axis_index: int,
	u_value: float,
	v_value: float,
	depth_value: float
) -> Vector3:
	var result: Vector3 = Vector3.ZERO
	result[u_axis_index] = u_value
	result[v_axis_index] = v_value
	result[depth_axis_index] = depth_value
	return result


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _extract_lane_index(cell_name: String) -> int:
	var suffix: String = cell_name.substr(cell_name_prefix.length())
	if suffix.is_valid_int():
		return suffix.to_int()
	return get_child_count()


func _create_unique_material() -> Material:
	var source_material: Material = cue_material
	if source_material == null:
		source_material = _create_default_material()
	var result: Material = source_material.duplicate(true) as Material
	result.resource_local_to_scene = true
	return result


func _create_default_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = "CellApproachCueDefaultMaterial"
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = default_cue_color
	material.emission_enabled = true
	material.emission = Color(
		default_cue_color.r,
		default_cue_color.g,
		default_cue_color.b,
		1.0
	)
	material.emission_energy_multiplier = default_emission_energy
	return material


func _clear_generated_cues() -> void:
	for child in get_children():
		if child.has_meta(GENERATED_META):
			remove_child(child)
			child.queue_free()


func _set_scene_owner(node: Node) -> void:
	if not Engine.is_editor_hint():
		return
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root != null:
		node.owner = edited_scene_root


func _average_values(values: Array) -> float:
	var total: float = 0.0
	for value in values:
		total += float(value)
	return total / float(maxi(values.size(), 1))


func _compute_source_signature() -> int:
	var signature: Array = [
		global_transform,
		cell_name_prefix,
		expected_cell_count,
		column_count,
		row_count,
		alignment_tolerance,
		cue_plane,
		gap_share,
		outer_width_scale,
		surface_offset_from_cell_front,
		front_side,
		cue_material,
		default_cue_color,
		default_emission_energy,
		preview_cues_in_editor,
	]
	if not is_instance_valid(cells_root):
		return hash(signature)
	for record in _collect_cell_records():
		var cell: Node3D = record["cell"]
		var cell_mesh: MeshInstance3D = record["mesh"]
		signature.append(cell.name)
		signature.append(cell_mesh.global_transform)
		signature.append(cell_mesh.get_aabb())
	return hash(signature)
