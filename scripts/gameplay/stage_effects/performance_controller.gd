extends Node


const Chart := preload("res://scripts/gameplay/stage_effects/performance_chart.gd")

enum Mode { GAMEPLAY_ONLY, AUTOMATIC_PERFORMANCE, PLAYER_DRIVEN_PERFORMANCE }

@export var player: StageEffectPlayer
@export var chart_player: ChartPlayer
@export var performance_chart: Script
@export var mode: Mode = Mode.PLAYER_DRIVEN_PERFORMANCE:
	set(value):
		mode = value
		_reset_nodes()

var cues: Array[Dictionary] = []
var _bindings := {}
var _holds := {}


func _ready() -> void:
	process_priority = 110
	player.note_judge.judged.connect(_on_result)
	player.gameplay_clock.clock_started.connect(_reset_nodes)
	player.gameplay_clock.clock_stopped.connect(_reset_nodes)
	player.gameplay_clock.clock_finished.connect(_reset_nodes)
	chart_player.chart_changed.connect(reload_chart)
	reload_chart()


func reload_chart() -> void:
	player.reset()
	bind([])
	if performance_chart == null or not chart_player.is_chart_loaded:
		return
	if not performance_chart.has_method("get_phrases"):
		push_warning("Performance chart requires static get_phrases()")
		return
	var compiler := Chart.new()
	bind(compiler.compile(performance_chart.call("get_phrases"), chart_player))
	for message: String in compiler.warnings:
		push_warning("Performance chart: " + message)


func bind(compiled: Array[Dictionary]) -> void:
	_reset_nodes()
	cues = compiled
	_bindings.clear()
	for cue: Dictionary in cues:
		for id: String in cue.ids:
			if not _bindings.has(id):
				_bindings[id] = []
			_bindings[id].append(cue)
	_reset_nodes()


func _reset_nodes() -> void:
	_holds.clear()
	for cue: Dictionary in cues:
		player.stop_group(cue.group)
		cue.started = false
		cue.ended = false
		cue.gain = 1.0


func _on_result(result: Dictionary) -> void:
	if mode != Mode.PLAYER_DRIVEN_PERFORMANCE or not _bindings.has(result.note_id):
		return
	var id: String = result.note_id
	var kind: String = result.event_type
	if kind == "hold_started":
		_holds[id] = true
	elif result.note_type == "hold":
		_holds.erase(id)
	var gain: float = 1.0
	if result.judgment == "Miss":
		gain = 0.0
	elif result.judgment == "Bad":
		gain = 0.22
	for cue: Dictionary in _bindings[id]:
		if cue.ended:
			continue
		if kind in ["hold_released_early", "hold_failed"]:
			_end(cue)
		elif kind == "hold_completed":
			if cue.trigger == "complete":
				_trigger(cue, result.judgment_time, gain)
			elif cue.trigger == "sustain":
				_end(cue)
		elif cue.trigger == "hit":
			_trigger(cue, result.judgment_time, gain)


func _trigger(cue: Dictionary, time: float, gain: float) -> void:
	# A chord starts on the first result. Later results can only reduce it.
	cue.gain = minf(cue.gain, gain)
	if cue.gain == 0 or time >= cue.until:
		_end(cue)
	elif cue.started:
		player.set_group_gain(cue.group, cue.gain)
	else:
		cue.started = true
		for group: String in cue.get("clear", []):
			player.stop_group(group)
		player.play(cue.lights, time, cue.group, cue.gain)


func _end(cue: Dictionary) -> void:
	cue.ended = true
	player.stop_group(cue.group)


func _process(_delta: float) -> void:
	if mode == Mode.GAMEPLAY_ONLY or not player.gameplay_clock.can_process_gameplay():
		return
	var now := player.gameplay_clock.get_gameplay_time()
	for cue: Dictionary in cues:
		if cue.ended:
			continue
		if now >= cue.until:
			_end(cue)
		elif not cue.started and now >= cue.time:
			if mode == Mode.AUTOMATIC_PERFORMANCE:
				_trigger(cue, cue.time, 1.0)
			elif cue.trigger == "sustain" and _holds.has(cue.ids[0]):
				_trigger(cue, cue.time, 1.0)
