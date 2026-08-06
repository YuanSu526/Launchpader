@tool
class_name UnifiedBaseGridGenerator
extends MeshInstance3D


enum GridPlane {
	AUTO,
	XY,
	XZ,
	YZ,
}


const MIN_SIZE: float = 0.0001


@export_category("Source")

## The node containing Cell00 ... Cell15.
@export var cells_root: Node3D

## Only Node3D children whose names begin with this text are used.
@export var cell_name_prefix: String = "Cell"

@export_range(1, 16, 1)
var column_count: int = 4

@export_range(1, 16, 1)
var row_count: int = 4

## Maximum coordinate difference for Cells that belong to the same row/column.
@export_range(0.0001, 1.0, 0.0001)
var alignment_tolerance: float = 0.01


@export_category("Grid Geometry")

## AUTO treats the thinnest mesh axis as the depth axis.
@export var grid_plane: GridPlane = GridPlane.AUTO

## The outer border uses this fraction of the average internal gap.
## Keep this at 0.5 for a border whose width is half of cell_gap.
@export_range(0.0, 2.0, 0.01)
var outer_border_gap_ratio: float = 0.5

## Signed distance from the selected Cell front face.
## A small negative value places the Base Grid just behind the Cell surface.
@export_range(-0.1, 0.1, 0.0005)
var surface_offset_from_cell_front: float = -0.002

## Select which local face of the Cell points toward the player.
@export_enum("Negative:-1", "Positive:1")
var front_side: int = 1


@export_category("Appearance")

## Assign a transparent/emissive material here. If empty, the script creates
## a simple translucent, unshaded material.
@export var grid_material: Material

@export var default_grid_color: Color = Color(0.28, 0.72, 1.0, 0.22)

@export_range(0.0, 16.0, 0.1)
var default_emission_energy: float = 1.5


@export_category("Editor Generation")

## Watches Cell transforms and geometry while editing the scene.
@export var live_update_in_editor: bool = true

## Press this button to force a rebuild.
@export_tool_button("Rebuild Now")
var rebuild_now: Callable = _queue_rebuild

## Normally the editor-generated ArrayMesh is saved in the scene.
@export var generate_at_runtime: bool = false


var _rebuild_queued: bool = false
var _last_source_signature: int = 0


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(true)
		_queue_rebuild()
	elif generate_at_runtime:
		_rebuild_grid()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() or not live_update_in_editor:
		return

	var current_signature: int = _compute_source_signature()
	if current_signature != _last_source_signature:
		_last_source_signature = current_signature
		_queue_rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return

	_rebuild_queued = true
	call_deferred("_rebuild_grid")


func _rebuild_grid() -> void:
	_rebuild_queued = false

	if not is_instance_valid(cells_root):
		mesh = null
		return

	var cell_meshes: Array[MeshInstance3D] = _collect_cell_meshes()
	var expected_count: int = column_count * row_count
	if cell_meshes.size() != expected_count:
		mesh = null
		push_warning(
			"UnifiedBaseGridGenerator expected %d Cells, but found %d."
			% [expected_count, cell_meshes.size()]
		)
		return

	var first_mesh: MeshInstance3D = cell_meshes[0]
	var first_size: Vector3 = _get_physical_mesh_size(first_mesh)
	var plane_axes: Vector3i = _get_plane_axes(first_size)
	var u_axis_index: int = plane_axes.x
	var v_axis_index: int = plane_axes.y
	var depth_axis_index: int = plane_axes.z

	var reference_basis: Basis = first_mesh.global_transform.basis.orthonormalized()
	var reference_origin: Vector3 = _get_mesh_world_center(first_mesh)
	var reference_inverse: Basis = reference_basis.inverse()

	var rectangles: Array[Dictionary] = []
	var u_centers: Array[float] = []
	var v_centers: Array[float] = []
	var average_depth: float = 0.0

	for cell_mesh in cell_meshes:
		var physical_size: Vector3 = _get_physical_mesh_size(cell_mesh)
		var center_in_reference: Vector3 = (
			reference_inverse
			* (_get_mesh_world_center(cell_mesh) - reference_origin)
		)
		var center_u: float = center_in_reference[u_axis_index]
		var center_v: float = center_in_reference[v_axis_index]
		var half_u: float = physical_size[u_axis_index] * 0.5
		var half_v: float = physical_size[v_axis_index] * 0.5

		rectangles.append({
			"center_u": center_u,
			"center_v": center_v,
			"u_min": center_u - half_u,
			"u_max": center_u + half_u,
			"v_min": center_v - half_v,
			"v_max": center_v + half_v,
		})
		u_centers.append(center_u)
		v_centers.append(center_v)
		average_depth += physical_size[depth_axis_index]

	average_depth /= float(cell_meshes.size())

	var column_centers: Array[float] = _cluster_coordinates(u_centers)
	var row_centers: Array[float] = _cluster_coordinates(v_centers)
	if column_centers.size() != column_count or row_centers.size() != row_count:
		mesh = null
		push_warning(
			(
				"UnifiedBaseGridGenerator found %d columns and %d rows; "
				+ "expected %d x %d. Check Grid Plane and Alignment Tolerance."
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
		rectangles,
		column_centers,
		"center_u",
		"u_min",
		"u_max"
	)
	var row_edges: Array[Vector2] = _calculate_axis_edges(
		rectangles,
		row_centers,
		"center_v",
		"v_min",
		"v_max"
	)

	var average_u_gap: float = _get_average_gap(column_edges)
	var average_v_gap: float = _get_average_gap(row_edges)
	var outer_u_width: float = average_u_gap * outer_border_gap_ratio
	var outer_v_width: float = average_v_gap * outer_border_gap_ratio

	if column_count == 1:
		outer_u_width = _average_axis_size(column_edges) * 0.1
	if row_count == 1:
		outer_v_width = _average_axis_size(row_edges) * 0.1

	outer_u_width = maxf(outer_u_width, MIN_SIZE)
	outer_v_width = maxf(outer_v_width, MIN_SIZE)

	var u_bands: Array[Vector2] = _build_grid_bands(
		column_edges,
		outer_u_width
	)
	var v_bands: Array[Vector2] = _build_grid_bands(
		row_edges,
		outer_v_width
	)

	var grid_u_min: float = u_bands[0].x
	var grid_u_max: float = u_bands[u_bands.size() - 1].y
	var grid_v_min: float = v_bands[0].x
	var grid_v_max: float = v_bands[v_bands.size() - 1].y

	var local_u_axis: Vector3 = _get_basis_axis(reference_basis, u_axis_index)
	var local_v_axis: Vector3 = _get_basis_axis(reference_basis, v_axis_index)
	var depth_axis: Vector3 = _get_basis_axis(
		reference_basis,
		depth_axis_index
	).normalized()
	var desired_normal: Vector3 = depth_axis * float(front_side)
	var surface_origin: Vector3 = (
		reference_origin
		+ desired_normal
		* (average_depth * 0.5 + surface_offset_from_cell_front)
	)

	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	# Horizontal bands own every intersection. Each one is a single quad that
	# spans the complete Grid width.
	for v_band in v_bands:
		_append_quad(
			vertices,
			normals,
			uvs,
			indices,
			grid_u_min,
			grid_u_max,
			v_band.x,
			v_band.y,
			grid_u_min,
			grid_u_max,
			grid_v_min,
			grid_v_max,
			surface_origin,
			local_u_axis,
			local_v_axis,
			desired_normal
		)

	# Vertical bands are split at each horizontal band. They only occupy the
	# row openings, so no pixel of the transparent Mesh is drawn twice.
	for u_band in u_bands:
		for row_edge in row_edges:
			_append_quad(
				vertices,
				normals,
				uvs,
				indices,
				u_band.x,
				u_band.y,
				row_edge.x,
				row_edge.y,
				grid_u_min,
				grid_u_max,
				grid_v_min,
				grid_v_max,
				surface_origin,
				local_u_axis,
				local_v_axis,
				desired_normal
			)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var generated_mesh: ArrayMesh = ArrayMesh.new()
	generated_mesh.resource_name = "UnifiedBaseGridMesh"
	generated_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	generated_mesh.surface_set_material(
		0,
		grid_material if grid_material != null else _create_default_material()
	)
	mesh = generated_mesh
	_last_source_signature = _compute_source_signature()


func _collect_cell_meshes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if not is_instance_valid(cells_root):
		return result

	for child in cells_root.get_children():
		if not (child is Node3D):
			continue
		if not String(child.name).begins_with(cell_name_prefix):
			continue

		var cell_mesh: MeshInstance3D = _find_first_mesh_instance(child as Node3D)
		if cell_mesh == null or cell_mesh.mesh == null:
			push_warning(
				"UnifiedBaseGridGenerator could not find a MeshInstance3D under %s."
				% child.name
			)
			continue
		result.append(cell_mesh)

	return result


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D

	for child in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found

	return null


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
	match grid_plane:
		GridPlane.XY:
			return Vector3i(0, 1, 2)
		GridPlane.XZ:
			return Vector3i(0, 2, 1)
		GridPlane.YZ:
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


func _cluster_coordinates(values: Array[float]) -> Array[float]:
	var sorted_values: Array[float] = values.duplicate()
	sorted_values.sort()

	var clusters: Array = []
	for value in sorted_values:
		if clusters.is_empty():
			clusters.append([value])
			continue

		var current_cluster: Array = clusters[clusters.size() - 1]
		var cluster_average: float = _average_values(current_cluster)
		if absf(value - cluster_average) <= alignment_tolerance:
			current_cluster.append(value)
		else:
			clusters.append([value])

	var result: Array[float] = []
	for cluster in clusters:
		result.append(_average_values(cluster))
	return result


func _calculate_axis_edges(
	rectangles: Array[Dictionary],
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

		for rectangle in rectangles:
			if absf(float(rectangle[center_key]) - axis_center) > alignment_tolerance:
				continue
			minimum_total += float(rectangle[minimum_key])
			maximum_total += float(rectangle[maximum_key])
			match_count += 1

		if match_count > 0:
			result.append(Vector2(
				minimum_total / float(match_count),
				maximum_total / float(match_count)
			))

	return result


func _get_average_gap(axis_edges: Array[Vector2]) -> float:
	if axis_edges.size() < 2:
		return 0.0

	var total: float = 0.0
	for index in range(axis_edges.size() - 1):
		total += maxf(
			axis_edges[index + 1].x - axis_edges[index].y,
			0.0
		)
	return total / float(axis_edges.size() - 1)


func _average_axis_size(axis_edges: Array[Vector2]) -> float:
	var total: float = 0.0
	for edge in axis_edges:
		total += maxf(edge.y - edge.x, 0.0)
	return total / float(maxi(axis_edges.size(), 1))


func _build_grid_bands(
	axis_edges: Array[Vector2],
	outer_width: float
) -> Array[Vector2]:
	var bands: Array[Vector2] = []
	bands.append(Vector2(
		axis_edges[0].x - outer_width,
		axis_edges[0].x
	))

	for index in range(axis_edges.size() - 1):
		var band_start: float = axis_edges[index].y
		var band_end: float = axis_edges[index + 1].x
		if band_end - band_start >= MIN_SIZE:
			bands.append(Vector2(band_start, band_end))

	bands.append(Vector2(
		axis_edges[axis_edges.size() - 1].y,
		axis_edges[axis_edges.size() - 1].y + outer_width
	))
	return bands


func _append_quad(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	u_min: float,
	u_max: float,
	v_min: float,
	v_max: float,
	grid_u_min: float,
	grid_u_max: float,
	grid_v_min: float,
	grid_v_max: float,
	surface_origin: Vector3,
	u_axis: Vector3,
	v_axis: Vector3,
	desired_world_normal: Vector3
) -> void:
	var world_points: Array[Vector3] = [
		surface_origin + u_axis * u_min + v_axis * v_min,
		surface_origin + u_axis * u_max + v_axis * v_min,
		surface_origin + u_axis * u_max + v_axis * v_max,
		surface_origin + u_axis * u_min + v_axis * v_max,
	]
	var base_index: int = vertices.size()
	var local_normal: Vector3 = (
		global_transform.basis.inverse() * desired_world_normal
	).normalized()

	for point in world_points:
		vertices.append(to_local(point))
		normals.append(local_normal)

	var uv_width: float = maxf(grid_u_max - grid_u_min, MIN_SIZE)
	var uv_height: float = maxf(grid_v_max - grid_v_min, MIN_SIZE)
	uvs.append(Vector2(
		(u_min - grid_u_min) / uv_width,
		1.0 - (v_min - grid_v_min) / uv_height
	))
	uvs.append(Vector2(
		(u_max - grid_u_min) / uv_width,
		1.0 - (v_min - grid_v_min) / uv_height
	))
	uvs.append(Vector2(
		(u_max - grid_u_min) / uv_width,
		1.0 - (v_max - grid_v_min) / uv_height
	))
	uvs.append(Vector2(
		(u_min - grid_u_min) / uv_width,
		1.0 - (v_max - grid_v_min) / uv_height
	))

	var natural_normal: Vector3 = u_axis.cross(v_axis).normalized()
	if natural_normal.dot(desired_world_normal) >= 0.0:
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


func _get_basis_axis(source_basis: Basis, axis_index: int) -> Vector3:
	match axis_index:
		0:
			return source_basis.x.normalized()
		1:
			return source_basis.y.normalized()
		_:
			return source_basis.z.normalized()


func _average_values(values: Array) -> float:
	var total: float = 0.0
	for value in values:
		total += float(value)
	return total / float(maxi(values.size(), 1))


func _create_default_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = "UnifiedBaseGridDefaultMaterial"
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = default_grid_color
	material.emission_enabled = true
	material.emission = Color(
		default_grid_color.r,
		default_grid_color.g,
		default_grid_color.b,
		1.0
	)
	material.emission_energy_multiplier = default_emission_energy
	return material


func _compute_source_signature() -> int:
	var signature: Array = [
		global_transform,
		cell_name_prefix,
		column_count,
		row_count,
		alignment_tolerance,
		grid_plane,
		outer_border_gap_ratio,
		surface_offset_from_cell_front,
		front_side,
		default_grid_color,
		default_emission_energy,
	]

	if not is_instance_valid(cells_root):
		return hash(signature)

	for cell_mesh in _collect_cell_meshes():
		signature.append(cell_mesh.get_instance_id())
		signature.append(cell_mesh.global_transform)
		signature.append(cell_mesh.get_aabb())

	return hash(signature)
