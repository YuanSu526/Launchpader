extends Node


@export_category("References")
@export var cells_root: Node3D
@export var note_judge: NoteJudge

@export_category("Cell Appearance")
@export var inactive_color: Color = Color(0.661, 0.697, 0.76, 0.059)
@export var active_color: Color = Color(0.87, 0.918, 1.0, 0.275)


const CELL_ACTIONS: Array[StringName] = [
	&"cell_00", # 5
	&"cell_01", # 6
	&"cell_02", # 7
	&"cell_03", # 8

	&"cell_04", # R
	&"cell_05", # T
	&"cell_06", # Y
	&"cell_07", # U

	&"cell_08", # F
	&"cell_09", # G
	&"cell_10", # H
	&"cell_11", # J

	&"cell_12", # V
	&"cell_13", # B
	&"cell_14", # N
	&"cell_15", # M
]


var cell_materials: Array[StandardMaterial3D] = []


func _ready() -> void:
	print("CellInputController started")

	if cells_root == null:
		push_error("CellInputController: Cells Root has not been assigned.")
		return

	if note_judge == null:
		push_error("CellInputController: Note Judge has not been assigned.")
		return

	var template_cell: MeshInstance3D = (
		cells_root.get_node_or_null("Cell00") as MeshInstance3D
	)

	if template_cell == null:
		push_error("CellInputController: Cell00 could not be found.")
		return

	var template_material: StandardMaterial3D = (
		template_cell.material_override as StandardMaterial3D
	)

	if template_material == null:
		push_error(
			"CellInputController: Cell00 needs a StandardMaterial3D "
			+ "in Material Override."
		)
		return

	for index: int in range(CELL_ACTIONS.size()):
		var cell_name: String = "Cell%02d" % index
		var cell: MeshInstance3D = (
			cells_root.get_node_or_null(cell_name) as MeshInstance3D
		)

		if cell == null:
			push_error("%s could not be found." % cell_name)
			return

		var unique_material: StandardMaterial3D = (
			template_material.duplicate() as StandardMaterial3D
		)

		unique_material.albedo_color = inactive_color
		cell.material_override = unique_material
		cell_materials.append(unique_material)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.echo:
		return

	for index: int in range(CELL_ACTIONS.size()):
		var action: StringName = CELL_ACTIONS[index]

		if event.is_action_pressed(action):
			handle_cell_pressed(index)

		elif event.is_action_released(action):
			# 同一判定格的全部绑定输入都松开后，
			# 才将该 Lane 视为松开。
			if not Input.is_action_pressed(action):
				handle_cell_released(index)

func handle_cell_pressed(index: int) -> void:
	set_cell_active(index, true)

	if note_judge == null:
		push_error("CellInputController: Note Judge has not been assigned.")
		return

	# NoteJudge records the held state before attempting a Tap/Hold Head hit.
	note_judge.handle_lane_pressed(index)


func handle_cell_released(index: int) -> void:
	set_cell_active(index, false)

	if note_judge == null:
		push_error("CellInputController: Note Judge has not been assigned.")
		return

	note_judge.handle_lane_released(index)


func set_cell_active(index: int, active: bool) -> void:
	if index < 0 or index >= cell_materials.size():
		return

	var material: StandardMaterial3D = cell_materials[index]
	material.albedo_color = active_color if active else inactive_color
