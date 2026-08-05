@tool
class_name HoldNotePreview
extends HoldNoteMoving


@export_category("Preview")
@export var preview_enabled: bool = true
@export var spawn_points_root: Node3D
@export var note_targets_root: Node3D

@export_range(0, 15, 1)
var lane_index: int = 0

@export_category("Progress")

@export_range(-1.0, 1.0, 0.01)
var whole_progress_offset: float = 0.0

@export_range(-1.0, 2.0, 0.01)
var head_progress: float = 0.6

@export_range(-1.0, 2.0, 0.01)
var tail_progress: float = 0.2


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		super._process(delta)
		return

	if not preview_enabled:
		_hide_all_visuals()
		return

	_refresh_preview()


func _refresh_preview() -> void:
	if spawn_points_root == null or note_targets_root == null:
		_hide_all_visuals()
		return

	if (
		lane_index < 0
		or lane_index >= spawn_points_root.get_child_count()
		or lane_index >= note_targets_root.get_child_count()
	):
		_hide_all_visuals()
		return

	var preview_spawn := (
		spawn_points_root.get_child(lane_index) as Node3D
	)
	var preview_target := (
		note_targets_root.get_child(lane_index) as Node3D
	)

	if preview_spawn == null or preview_target == null:
		_hide_all_visuals()
		return

	_apply_visuals(
		preview_spawn.global_position,
		preview_target.global_position,
		head_progress + whole_progress_offset,
		tail_progress + whole_progress_offset
	)
