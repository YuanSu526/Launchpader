extends SceneTree


# Run with --script res://tests/stage_effects_playback.gd -- a (or b).
var results: Array[Dictionary] = []
var active_frames: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var demo := "a" if args.has("a") else "b"
	var scene := load("res://scenes/gameplay/stage_demo_%s.tscn" % demo) as PackedScene
	var game := scene.instantiate()
	var auto := game.get_node("Tunnel/JudgmentSurface/AutomaticCellInputController") as AutomaticInputCellController
	auto.automatic_input_enabled = true
	var judge := game.get_node("NoteJudge") as NoteJudge
	judge.judged.connect(func(r: Dictionary) -> void: results.append(r))
	root.add_child(game)
	var clock := judge.gameplay_clock
	var player := game.get_node("StageEffects/StageEffectPlayer") as StageEffectPlayer
	var paused_ok: bool = false
	var start := Time.get_ticks_msec()
	while clock.is_running and Time.get_ticks_msec() - start < 85000:
		await process_frame
		if not player.events.is_empty():
			active_frames += 1
		if clock.gameplay_time > 0.9 and not paused_ok:
			clock.pause_gameplay()
			var t := clock.gameplay_time
			var colors := player._frame.duplicate()
			await create_timer(0.3).timeout
			paused_ok = clock.is_paused and clock.gameplay_time == t and colors == player._frame
			clock.resume_gameplay()
			if not paused_ok:
				break
	var success := paused_ok and not clock.is_running and clock.gameplay_time > 66.0
	success = success and active_frames > 0 and player.events.is_empty()
	success = success and results.size() == (4 if demo == "a" else 26)
	for result: Dictionary in results:
		if result.note_type == "hold":
			print(result.event_type, " at ", result.judgment_time)
		if result.judgment in ["Miss", "Bad"]:
			success = false
	print("Demo ", demo, " success=", success, " t=", clock.gameplay_time,
		" pause=", paused_ok, " remaining=", player.events.size(), " results=", results.size())
	quit(int(not success))
