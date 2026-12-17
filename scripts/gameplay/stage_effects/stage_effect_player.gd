class_name StageEffectPlayer
extends Node


@export var gameplay_clock: GameplayClock
@export var grid: GridLightController
@export var note_judge: NoteJudge

var _feedback := {}
var events: Array[Dictionary] = []
var _frame := PackedColorArray()


func _ready() -> void:
	process_priority = 120
	_frame.resize(GridLightController.COUNT)
	note_judge.judged.connect(_confirm)
	gameplay_clock.clock_started.connect(reset)
	gameplay_clock.clock_stopped.connect(reset)
	gameplay_clock.clock_finished.connect(reset)
	reset()


func _process(_delta: float) -> void:
	if gameplay_clock.can_process_gameplay():
		sample_at(gameplay_clock.get_gameplay_time())


# Copy once on admission. Templates can be shared by successive plays.
func play(lights: Array, start: float, group: String, gain: float = 1.0) -> void:
	for light: Dictionary in lights:
		var event := light.duplicate()
		event.start = start + light.get("delay", 0.0)
		event.group = group
		event.gain = gain
		event.fade_in = light.get("fade_in", 0.0)
		event.hold = light.get("hold", 0.12)
		event.fade_out = light.get("fade_out", 0.25)
		event.duration = event.fade_in + event.hold + event.fade_out
		event.alpha = light.get("alpha", 0.3) * light.color.a
		event.brightness = light.get("brightness", 1.0)
		events.append(event)


func set_group_gain(group: String, gain: float) -> void:
	for event: Dictionary in events:
		if event.group == group:
			event.gain = gain


func stop_group(group: String) -> void:
	for i: int in range(events.size() - 1, -1, -1):
		if events[i].group == group:
			events.remove_at(i)


func _confirm(result: Dictionary) -> void:
	var color := Color(0.82, 1.0, 1.0, 0.29)
	if result.judgment in ["Bad", "Miss"]:
		color = Color(0.9, 0.27, 0.33, 0.13)
	_feedback[result.lane] = {"start": result.judgment_time, "color": color}
	grid.set_judgment(result.lane, color)


func reset() -> void:
	for cell: int in _feedback:
		grid.set_judgment(cell, Color.TRANSPARENT)
	_feedback.clear()
	events.clear()
	grid.clear_lights()
	_frame.fill(Color.TRANSPARENT)
	grid.present(_frame)


# Stable compaction preserves source-over order and drops expired lights.
func sample_at(now: float) -> void:
	for cell: int in GridLightController.COUNT:
		if not _feedback.has(cell):
			continue
		var flash: Dictionary = _feedback[cell]
		var remaining := clampf(1.0 - (now - flash.start) / 0.12, 0.0, 1.0)
		var color: Color = flash.color
		color.a *= remaining
		grid.set_judgment(cell, color)
		if remaining == 0:
			_feedback.erase(cell)
	_frame.fill(Color.TRANSPARENT)
	var kept: int = 0
	for event: Dictionary in events:
		var t: float = now - event.start
		if t >= event.duration:
			continue
		events[kept] = event
		kept += 1
		if t < 0.0:
			continue
		var envelope: float = 1.0
		if t < event.fade_in:
			envelope = t / event.fade_in
		elif event.fade_out > 0.0:
			envelope = minf(1.0, (event.duration - t) / event.fade_out)
		var color: Color = event.color
		if event.has("end_color"):
			color = color.lerp(event.end_color, t / event.duration)
		color *= event.brightness
		color.a = clampf(event.alpha * event.gain * envelope, 0.0, 1.0)
		_frame[event.cell] = _frame[event.cell].blend(color)
	events.resize(kept)
	grid.present(_frame)
