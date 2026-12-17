extends Node


@export_category("References")
@export var grid_lights: GridLightController
@export var note_judge: NoteJudge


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
	if grid_lights != null:
		grid_lights.set_input(index, active)
