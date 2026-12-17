extends SceneTree


var failures: int = 0
var checks: int = 0
var game: Node
var grid: GridLightController


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	game = load("res://scenes/gameplay/gameplay.tscn").instantiate()
	root.add_child(game)
	grid = game.get_node("StageEffects/GridLightController")
	test_grid()
	test_events()
	test_templates()
	test_legacy_playback()
	test_judgments()
	test_demo_a()
	test_demo_b()
	test_validation()
	test_keyboard()
	print("Stage tests: %d checks, %d failures" % [checks, failures])
	game.queue_free()
	await process_frame
	quit(int(failures > 0))


func test_grid() -> void:
	var unique := {}
	for i: int in 16:
		var mesh := grid.cells_root.get_node("Cell%02d" % i) as MeshInstance3D
		unique[mesh.material_override] = true
		check(mesh.position.is_equal_approx(Vector3(0, (1.5 - floori(i / 4.0)) * 2.15,
			(i % 4 - 1.5) * 2.15)), "grid mapping %d" % i)
	check(unique.size() == 16, "material isolation")
	grid.set_light(5, Color.BLUE)
	grid.set_light(6, Color.RED)
	var blue := grid.materials[5].albedo_color
	check(blue.b > blue.r and blue.a <= 0.35001, "blue capped")
	check(grid.materials[6].albedo_color.r > 0.8, "second cell")
	check(grid.materials[7].albedo_color == grid.inactive_color, "untouched")
	grid.set_input(5, true)
	check(grid.materials[5].albedo_color == grid.active_color, "input priority")
	grid.set_judgment(5, Color.GREEN)
	check(grid.materials[5].albedo_color == Color.GREEN, "judgment priority")
	grid.set_judgment(5, Color.TRANSPARENT)
	grid.set_input(5, false)
	check(grid.materials[5].albedo_color == blue, "release preserves light")
	grid.stage_effects_enabled = false
	grid.refresh()
	check(grid.materials[5].albedo_color == grid.inactive_color, "switch off")
	grid.set_input(6, true)
	grid.clear_lights()
	check(grid.materials[6].albedo_color == grid.active_color, "clear preserves input")
	grid.set_input(6, false)
	grid.stage_effects_enabled = true
	grid.refresh()
	check(grid.materials[6].albedo_color == grid.inactive_color, "restored")


func test_events() -> void:
	var player := game.get_node("StageEffects/StageEffectPlayer") as StageEffectPlayer
	var clock := player.gameplay_clock
	var light := {"cell": 0, "color": Color.BLUE, "alpha": 0.25, "delay": 1.0,
		"fade_in": 1.0, "hold": 1.0, "fade_out": 1.0}
	player.play([light], 0.0, "a")
	for t: float in [0.5, 1.5, 2.5, 3.5]:
		player.sample_at(t)
		var expected := 0.0 if t < 1.0 else (0.25 if t == 2.5 else 0.125)
		check(is_equal_approx(player._frame[0].a, expected), "envelope %s" % t)
	player.play([{"cell": 0, "color": Color.RED}], 3.5, "b")
	player.sample_at(3.5)
	check(player._frame[0].r > 0 and player._frame[0].b > 0, "overlap")
	player.stop_group("b")
	player.sample_at(3.5)
	check(is_equal_approx(player._frame[0].a, 0.125), "independent stop")
	player.sample_at(4.0)
	check(player.events.is_empty(), "expired")
	for i: int in 1024:
		light.cell = i % 16
		player.play([light], i % 16 * 0.01, "stress")
	player.sample_at(1.5)
	check(player._frame[0].a > 0.9 and player._frame[15].a > 0.9, "all lanes")
	player.sample_at(5.0)
	check(player.events.is_empty(), "compaction")
	player.play([light], -4.0, "pause")
	clock.pause_gameplay()
	player._process(5.0)
	check(player.events.size() == 1, "pause")
	clock.resume_gameplay()
	clock.update_lead_in(0.5)
	player._process(0)
	check(is_equal_approx(player._frame[15].a, 0.125), "resume")
	clock.start_gameplay()
	check(player.events.is_empty() and player._frame[15].a == 0, "restart")


func test_templates() -> void:
	const Library := preload("res://scripts/gameplay/stage_effects/stage_effect_library.gd")
	var expected := [1, 4, 4, 16, 7, 16, 16, 4, 12, 32, 8, 8, 16]
	for i: int in Library.NAMES.size():
		var lights := Library.build(Library.NAMES[i], {"pattern": Library.X})
		check(lights.size() == expected[i], Library.NAMES[i])
	var weights := Library.X.duplicate()
	weights[0] = 0.25
	var build := Library.build("pattern_build", {"pattern": weights})
	check(build[0].brightness == 0.25 and build[1].cell == 3, "weighted pattern")
	check(build[0].hold > build[7].hold and build[7].delay > 0, "build accumulates")
	for direction: String in ["left", "right", "up", "down"]:
		var lights := Library.build("scan", {"direction": direction})
		check((lights[0].delay > lights[15].delay) == (direction in ["up", "left"]), direction)
	var player := game.get_node("StageEffects/StageEffectPlayer") as StageEffectPlayer
	player.play(Library.build("flash_cell"), -3, "formal")
	var preview := game.get_node("StageEffects/StageEffectTestController")
	var key := InputEventKey.new()
	key.pressed = true
	for code: int in preview.KEYS:
		key.physical_keycode = code
		preview._unhandled_key_input(key)
	check(player.events.size() > 100, "all previews")
	key.physical_keycode = KEY_0
	preview._unhandled_key_input(key)
	check(player.events.size() == 1, "preview isolation")
	player.reset()


var results: Array[Dictionary] = []


func _step(t: float) -> void:
	var clock := game.get_node("GameplayClock") as GameplayClock
	clock.gameplay_time = t
	game.get_node("ChartPlayer").process_chart_events()
	for note: Node in game.get_node("Tunnel/Notes").get_children():
		if not note.is_queued_for_deletion():
			note._process(0)
	game.get_node("StageEffects/PerformanceController")._process(0)
	game.get_node("StageEffects/StageEffectPlayer").sample_at(t)


func _press(lane: int, release: bool = true) -> void:
	var input := game.get_node("Tunnel/JudgmentSurface/CellInputController")
	input.handle_cell_pressed(lane)
	if release:
		input.handle_cell_released(lane)


func _cue(ids: Array, trigger: String, t: float) -> Dictionary:
	return {"ids": ids, "trigger": trigger, "time": t, "until": 6.0,
		"group": trigger + ids[0], "lights": [{"cell": 7, "color": Color.BLUE, "hold": 2.0}]}


func test_legacy_playback() -> void:
	var judge := game.get_node("NoteJudge") as NoteJudge
	var auto := game.get_node("Tunnel/JudgmentSurface/AutomaticCellInputController") as AutomaticInputCellController
	var collect := func(r: Dictionary) -> void: results.append(r)
	judge.judged.connect(collect)
	auto.build_automatic_schedule()
	for i: int in range(-300, 6701):
		_step(i * 0.01)
		auto.process_automatic_events()
	var heads := {}
	for r: Dictionary in results:
		if r.event_type in ["tap_hit", "hold_started"]:
			heads[r.note_id] = true
	check(heads.size() == 278, "legacy Tap/Hold playback")
	check(game.get_node("StageEffects/StageEffectPlayer").events.is_empty(), "legacy no stage cues")
	judge.judged.disconnect(collect)
	results.clear()
	judge.gameplay_clock.start_gameplay()


func test_judgments() -> void:
	var chart := game.get_node("ChartPlayer") as ChartPlayer
	var controller := game.get_node("StageEffects/PerformanceController")
	var player := game.get_node("StageEffects/StageEffectPlayer") as StageEffectPlayer
	var clock := player.gameplay_clock
	var input := game.get_node("Tunnel/JudgmentSurface/CellInputController")
	player.note_judge.judged.connect(func(r: Dictionary) -> void: results.append(r))
	var legacy := {}
	for event: Dictionary in chart.chart_events:
		legacy[event.note_id] = true
	check(legacy.size() == 278, "legacy chart 11")
	check(chart.load_chart_events([
		{"lane": 0, "chart_time": 1.0}, {"lane": 0, "chart_time": 1.5},
		{"lane": 1, "chart_time": 2.0, "note_id": "left"},
		{"lane": 2, "chart_time": 2.0, "note_id": "right"},
		{"lane": 3, "chart_time": 3.0, "end_chart_time": 5.0,
			"note_id": "long", "note_type": "hold"}
	]), "load mixed chart")
	var compiled: Array[Dictionary] = [_cue(["@0"], "hit", 1.0), _cue(["left", "right"], "hit", 2.0),
		_cue(["long"], "sustain", 3.25), _cue(["long"], "complete", 5.0)]
	controller.bind(compiled)
	_step(1.0)
	_press(9)
	check(results.is_empty() and player.events.is_empty(), "empty press")
	_press(0)
	_press(0)
	check(results.size() == 1 and results[0].note_id == "@0" and results[0].judgment == "Perfect",
		"tap exactly once")
	check(player.events.size() == 1, "bound tap")
	_step(1.7)
	_step(1.8)
	check(results.size() == 2 and results[1].event_type == "tap_miss", "single miss")
	_step(2.0)
	_press(1)
	check(player.events.size() == 2, "chord immediate")
	_step(2.16)
	check(player.events.size() == 1 and results.size() == 4, "chord partial miss")
	_step(3.0)
	_press(3, false)
	_step(3.3)
	check(results.back().event_type == "hold_started" and player.events.size() == 1, "sustain")
	input.handle_cell_released(3)
	_step(3.305)
	_press(3, false)
	check(results.size() == 5 and player.events.size() == 1, "grace recovery")
	_step(3.5)
	input.handle_cell_released(3)
	_step(3.52)
	check(results.size() == 6 and results.back().event_type == "hold_released_early"
		and player.events.is_empty(), "failed hold")
	clock.start_gameplay()
	check(game.get_node("Tunnel/Notes").get_child_count() == 0, "clear old notes")
	_step(1.13)
	_press(0)
	check(player.events[0].gain < 0.3, "Bad weakens")
	_step(2.0)
	_press(1)
	_press(2)
	check(player.events.size() == 2, "double starts once")
	_step(3.0)
	_press(3, false)
	_step(3.3)
	clock.gameplay_time = 5.004
	input.handle_cell_released(3)
	_step(5.004)
	check(results.back().event_type == "hold_completed" and player.events.size() == 1
		and player.events[0].group == "completelong", "hold finish")
	clock.start_gameplay()
	_step(0.8)
	_step(1.8)
	_step(2.4)
	_step(3.14)
	_press(3)
	check(results.back().event_type == "hold_failed" and results.back().judgment == "Bad",
		"Bad Hold head")
	_step(4.0)
	check(player.events.is_empty(), "no sustain after Bad")
	clock.start_gameplay()
	_step(0.8)
	_step(1.8)
	_step(2.4)
	_step(3.16)
	check(results.back().event_type == "hold_failed" and results.back().judgment == "Miss",
		"Hold head Miss")
	clock.start_gameplay()
	_step(0.8)
	_step(1.8)
	_step(2.4)
	_step(3.0)
	_press(3, false)
	_step(4.95)
	input.handle_cell_released(3)
	check(results.back().event_type == "hold_completed" and results.back().timing_error < 0,
		"valid early completion")
	chart.unload_chart()
	check(player.events.is_empty() and controller.cues.is_empty(), "unload")


func _demo(letter: String) -> Node:
	game.queue_free()
	game = load("res://scenes/gameplay/stage_demo_%s.tscn" % letter).instantiate()
	root.add_child(game)
	grid = game.get_node("StageEffects/GridLightController")
	results.clear()
	game.get_node("NoteJudge").judged.connect(func(r: Dictionary) -> void: results.append(r))
	return game.get_node("StageEffects/PerformanceController")


func _lit() -> int:
	var count: int = 0
	for color: Color in game.get_node("StageEffects/StageEffectPlayer")._frame:
		if color.a > 0.001:
			count += 1
	return count


func test_demo_a() -> void:
	var controller := _demo("a")
	var clock := game.get_node("GameplayClock") as GameplayClock
	check(controller.cues.size() == 3, "A loaded")
	_step(0.575)
	_press(4)
	_step(1.7)
	check(_lit() == 4, "A column")
	_step(2.075)
	_press(5)
	_press(6)
	_step(2.7)
	check(_lit() == 16 and grid.materials[2].albedo_color.b > 0.8, "A blue")
	_step(3.45)
	_press(7)
	_step(3.62)
	check(_lit() == 16 and grid.materials[2].albedo_color.r > 0.8, "A red")
	_step(4.7)
	check(_lit() == 0 and results.size() == 4, "A cleanup")
	clock.start_gameplay()
	_step(0.575)
	_press(4)
	_step(2.075)
	_press(6)
	_step(2.3)
	check(_lit() == 4, "A partial chord")
	_step(3.45)
	_press(7)
	_step(3.62)
	check(_lit() == 16, "A recovery")
	for mode: int in [0, 1, 2]:
		controller.mode = mode
		clock.start_gameplay()
		results.clear()
		for i: int in 30:
			_step(i * 0.1)
			if mode == 0 and i == 6:
				_press(4)
		check(_lit() == (16 if mode == 1 else 0), "A mode %d" % mode)
		check(results.size() == 3 and results[0].judgment == ("Perfect" if mode == 0 else "Miss"),
			"real judgments in mode %d" % mode)
	controller.chart_player.chart_offset = 0.4
	controller.chart_player.load_test_chart()
	check(is_equal_approx(controller.cues[0].time, 0.975)
		and is_equal_approx(controller.cues[0].until, 5.0), "offset once")


func test_demo_b() -> void:
	var controller := _demo("b")
	var clock := game.get_node("GameplayClock") as GameplayClock
	var auto := game.get_node("Tunnel/JudgmentSurface/AutomaticCellInputController") as AutomaticInputCellController
	check(controller.cues.size() == 25 and controller.chart_player.chart_events.size() == 25, "B loaded")
	auto.automatic_input_enabled = true
	auto.build_automatic_schedule()
	for i: int in range(-100, 1651):
		var t := i * 0.01
		_step(t)
		auto._process(0)
		if i in [40, 140, 240, 340]:
			check(_lit() == (floori(i / 100.0) + 1) * 4, "column progression")
		if i == 880:
			check(_lit() == 16, "hold pedal")
		if i == 1490:
			check(_lit() == 8, "built X")
		if i == 1568:
			check(_lit() == 16, "finale")
	check(_lit() == 0 and results.size() == 26, "B clean and unique")
	check(results.all(func(r: Dictionary) -> bool: return r.judgment == "Perfect"), "automatic inputs")
	auto.automatic_input_enabled = false
	clock.start_gameplay()
	check(_lit() == 0, "B reset")
	for i: int in 84:
		_step(i * 0.1)
		if i == 81:
			_press(8, false)
	check(_lit() == 16, "manual pedal active")
	game.get_node("Tunnel/JudgmentSurface/CellInputController").handle_cell_released(8)
	_step(8.51)
	_step(8.8)
	check(_lit() == 0, "early release cancels future pulse")
	_step(8.95)
	_press(11)
	_step(9.25)
	check(_lit() == 4, "tap still builds after failure")
	clock.stop_gameplay()
	check(_lit() == 0 and controller.player.events.is_empty(), "stop")


func test_validation() -> void:
	const Chart := preload("res://scripts/gameplay/stage_effects/performance_chart.gd")
	var compiler := Chart.new()
	var nodes := [
		{"node_id": "valid", "note_ids": [1], "effects": [{"effect": "flash_all"}]},
		{"node_id": "valid", "note_ids": [2]},
		{"node_id": "unknown", "note_ids": [555]},
		{"node_id": "binding", "note_ids": [2], "trigger": "complete"},
		{"node_id": "range", "note_ids": [13], "trigger": "sustain", "offset": 7.0},
		{"node_id": "combo", "note_ids": [1, 2]},
		{"node_id": "fx", "note_ids": [2], "effects": [{"effect": "no_such_fx"}]},
		{"node_id": "bad", "note_ids": [1], "effects": [null]}
	]
	for params: Dictionary in [{"cell": 16}, {"duration": -1}, {"pattern": [1]}, {"alpha": NAN},
		{"color": "red"}, {"cells": [5, "invalid"]}]:
		nodes.append({"node_id": nodes.size(), "note_ids": [1], "effects": [
			{"effect": "custom_pattern", "params": params}]})
	var cues := compiler.compile([{"phrase_id": "check", "start": 0.0, "end": 17.0,
		"nodes": nodes}], game.get_node("ChartPlayer"))
	check(cues.size() == 1 and compiler.warnings.size() == nodes.size() - 1, "invalid nodes isolated")


func _key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = down
	root.push_input(key)


func test_keyboard() -> void:
	var controller := _demo("a")
	_step(0.575)
	_key(KEY_R, true)
	check(results.size() == 1 and results[0].lane == 4, "physical R input")
	_key(KEY_R, false)
	_step(0.8)
	check(_lit() == 4 and not controller.player.note_judge.is_lane_pressed(4), "release R")
	_key(KEY_A, true)
	_key(KEY_A, false)
	_step(0.9)
	check(_lit() == 16 and results.size() == 1, "preview via viewport")
	_key(KEY_0, true)
	_key(KEY_0, false)
	_step(1.0)
	check(_lit() == 4, "stop preview via viewport")
	game.get_node("StageEffects/StageEffectTestController").shortcuts_enabled = false
	_key(KEY_A, true)
	_key(KEY_A, false)
	_step(1.1)
	check(_lit() == 4, "disabled preview")
	_step(2.075)
	_key(KEY_T, true)
	_key(KEY_Y, true)
	_key(KEY_T, false)
	_key(KEY_Y, false)
	_step(2.6)
	check(_lit() == 16 and results.size() == 3, "physical chord")
