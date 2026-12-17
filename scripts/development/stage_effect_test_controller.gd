extends Node


const Library := preload("res://scripts/gameplay/stage_effects/stage_effect_library.gd")
const KEYS := [KEY_Q, KEY_W, KEY_E, KEY_A, KEY_S, KEY_D, KEY_Z, KEY_X, KEY_C,
	KEY_1, KEY_2, KEY_3, KEY_9]

@export var player: StageEffectPlayer
@export var shortcuts_enabled: bool = true
@export_range(0, 15) var origin: int = 5
@export var color := Color("28adff")
@export_range(0.05, 3.0, 0.05) var duration: float = 0.6
@export_enum("down", "up", "left", "right") var direction: String = "down"


func _unhandled_key_input(event: InputEvent) -> void:
	if not shortcuts_enabled or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.get_modifiers_mask() != 0 or not player.gameplay_clock.can_process_gameplay():
		return
	if event.physical_keycode == KEY_0:
		player.stop_group("preview")
		return
	var index := KEYS.find(event.physical_keycode)
	if index < 0:
		return
	var effect: String = Library.NAMES[index]
	var params := {
		"origin": origin, "color": color, "duration": duration, "direction": direction,
		"pattern": Library.X, "interval": 0.35 if index == 9 else 0.095
	}
	player.play(Library.build(effect, params), player.gameplay_clock.get_gameplay_time(), "preview")
