@tool
extends Node3D

@export_category("Grid Layout")

@export_range(1, 16, 1)
var columns: int = 4

@export_range(1, 16, 1)
var rows: int = 4

@export_category("Cell Dimensions")

@export_category("Cell Dimensions")

@export var cell_thickness_x: float = 0.05
@export var cell_width_z: float = 1.0
@export var cell_height_y: float = 1.0

@export_category("Grid Spacing")

@export var horizontal_gap_z: float = 0.1
@export var vertical_gap_y: float = 0.1

@export_tool_button("Arrange and Resize Cells")
var arrange_button: Callable = arrange_cells


func arrange_cells() -> void:
	if not is_inside_tree():
		return

	var expected_count: int = columns * rows
	var cell_count: int = mini(get_child_count(), expected_count)

	var spacing_z: float = cell_width_z + horizontal_gap_z
	var spacing_y: float = cell_height_y + vertical_gap_y

	var start_z: float = -float(columns - 1) * spacing_z / 2.0
	var start_y: float = float(rows - 1) * spacing_y / 2.0

	for index: int in range(cell_count):
		var cell: MeshInstance3D = get_child(index) as MeshInstance3D

		if cell == null:
			push_warning(
				"Child %d is not a MeshInstance3D and was skipped." % index
			)
			continue

		var row: int = floori(index) / float(columns)
		var column: int = index % columns

		# Arrange the cell on the YZ plane.
		cell.position = Vector3(
			0.0,
			start_y - float(row) * spacing_y,
			start_z + float(column) * spacing_z
		)

		# Resize the BoxMesh geometry.
		var box_mesh: BoxMesh = cell.mesh as BoxMesh

		if box_mesh == null:
			push_warning(
				"%s does not contain a BoxMesh and was not resized." % cell.name
			)
			continue

		box_mesh.size = Vector3(
			cell_thickness_x,
			cell_height_y,
			cell_width_z
		)

		# Keep node scale neutral.
		cell.scale = Vector3.ONE
