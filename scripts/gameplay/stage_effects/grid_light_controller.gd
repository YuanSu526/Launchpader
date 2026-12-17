class_name GridLightController
extends Node


const COUNT: int = 16

@export_category("References")
@export var cells_root: Node3D

@export_category("Performance")
@export var stage_effects_enabled: bool = true
@export_range(0.0, 2.0, 0.01) var global_effect_brightness: float = 1.0
@export_range(0.0, 1.0, 0.01) var global_effect_opacity: float = 1.0
@export_range(0.0, 1.0, 0.01) var maximum_effect_alpha: float = 0.35

@export_category("Feedback")
@export var input_feedback_enabled: bool = true
@export var judgment_feedback_enabled: bool = true
@export var inactive_color: Color = Color(0.6627451, 0.69803923, 0.7607843, 0.05882353)
@export var active_color: Color = Color(0.87, 0.9176667, 1, 0.19607843)

var materials: Array[StandardMaterial3D] = []
var _lights := PackedColorArray()
var _animation := PackedColorArray()
var _pressed := PackedByteArray()
var _judgments := PackedColorArray()


func _ready() -> void:
	_lights.resize(COUNT)
	_animation.resize(COUNT)
	_animation.fill(Color.TRANSPARENT)
	_pressed.resize(COUNT)
	_judgments.resize(COUNT)
	_judgments.fill(Color.TRANSPARENT)
	clear_lights()
	var template := cells_root.get_node("Cell00").material_override as StandardMaterial3D
	for index: int in COUNT:
		var cell := cells_root.get_node("Cell%02d" % index) as MeshInstance3D
		var material := template.duplicate() as StandardMaterial3D
		cell.material_override = material
		materials.append(material)
	refresh()


func set_input(cell: int, pressed: bool) -> void:
	if cell >= 0 and cell < materials.size():
		_pressed[cell] = int(pressed)
		_render(cell)


func set_judgment(cell: int, color: Color) -> void:
	if cell >= 0 and cell < materials.size():
		_judgments[cell] = color
		_render(cell)


func set_light(
	cell: int, color: Color, brightness: float = 1.0, alpha: float = 1.0, enabled: bool = true
) -> void:
	if cell < 0 or cell >= materials.size():
		return
	var light := color * brightness
	light.a = clampf(color.a * alpha, 0.0, 1.0) if enabled else 0.0
	_lights[cell] = light
	_render(cell)


func clear_lights() -> void:
	_lights.fill(Color.TRANSPARENT)
	refresh()


func present(colors: PackedColorArray) -> void:
	for i: int in COUNT:
		_animation[i] = colors[i]
	refresh()


func refresh() -> void:
	for index: int in materials.size():
		_render(index)


func _render(cell: int) -> void:
	var result := inactive_color
	var source := _lights[cell].blend(_animation[cell])
	if stage_effects_enabled and source.a > 0.0:
		var light := (source * global_effect_brightness).clamp()
		light.a = minf(source.a * global_effect_opacity, maximum_effect_alpha)
		result = inactive_color.blend(light)
		result.a = maxf(inactive_color.a, minf(result.a, maximum_effect_alpha))
	if input_feedback_enabled and _pressed[cell]:
		result = active_color
	if judgment_feedback_enabled and _judgments[cell].a > 0.0:
		result = result.blend(_judgments[cell])
	if materials[cell].albedo_color != result:
		materials[cell].albedo_color = result
