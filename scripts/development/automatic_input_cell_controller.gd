class_name AutomaticInputCellController
extends Node


const LANE_COUNT: int = 16


@export_category("References")

@export var gameplay_clock: GameplayClock
@export var chart_player: ChartPlayer

# CellInputController 当前没有 class_name，所以这里使用 Node。
@export var cell_input_controller: Node


@export_category("Automatic Input")

@export var automatic_input_enabled: bool = true

# 自动测试时关闭真实键盘的 Cell 输入，避免玩家输入干扰。
@export var disable_manual_cell_input: bool = true

# Tap 按下后保持多久再松开。
@export_range(0.01, 0.20, 0.01)
var tap_press_duration: float = 0.04

# 略微提前触发以抵消一帧造成的延迟。
# 必须小于 Perfect Window 0.03 秒。
@export_range(0.0, 0.02, 0.001)
var press_lookahead: float = 0.01

@export var print_automatic_inputs: bool = false


var automatic_events: Array[Dictionary] = []
var next_automatic_event_index: int = 0
var lane_pressed_states: Array[bool] = []

var schedule_is_ready: bool = false


func _ready() -> void:
	process_priority = 100

	lane_pressed_states.resize(LANE_COUNT)
	lane_pressed_states.fill(false)

	if not validate_references():
		set_process(false)
		return

	chart_player.chart_changed.connect(reset_automatic_playback)
	gameplay_clock.clock_started.connect(_on_clock_started)
	gameplay_clock.clock_stopped.connect(_on_clock_stopped)
	gameplay_clock.clock_finished.connect(_on_clock_finished)

	if automatic_input_enabled and disable_manual_cell_input:
		cell_input_controller.set_process_input(false)

	# 等待 ChartPlayer 完成 _ready() 和测试谱加载。
	call_deferred("_try_build_schedule")


func _exit_tree() -> void:
	if (
		cell_input_controller != null
		and disable_manual_cell_input
	):
		cell_input_controller.set_process_input(true)


func _process(_delta: float) -> void:
	if not automatic_input_enabled:
		return

	if not schedule_is_ready:
		_try_build_schedule()

	if not schedule_is_ready:
		return

	if not gameplay_clock.can_process_gameplay():
		return

	process_automatic_events()


func validate_references() -> bool:
	if gameplay_clock == null:
		push_error(
			"AutomaticInputCellController: "
			+ "Gameplay Clock has not been assigned."
		)
		return false

	if chart_player == null:
		push_error(
			"AutomaticInputCellController: "
			+ "Chart Player has not been assigned."
		)
		return false

	if cell_input_controller == null:
		push_error(
			"AutomaticInputCellController: "
			+ "Cell Input Controller has not been assigned."
		)
		return false

	if not cell_input_controller.has_method("handle_cell_pressed"):
		push_error(
			"AutomaticInputCellController: "
			+ "Cell Input Controller needs handle_cell_pressed()."
		)
		return false

	if not cell_input_controller.has_method("handle_cell_released"):
		push_error(
			"AutomaticInputCellController: "
			+ "Cell Input Controller needs handle_cell_released()."
		)
		return false

	return true


func _try_build_schedule() -> void:
	if schedule_is_ready:
		return

	if chart_player == null or not chart_player.is_chart_loaded:
		return

	build_automatic_schedule()


func build_automatic_schedule() -> void:
	automatic_events.clear()
	next_automatic_event_index = 0

	for chart_event: Dictionary in chart_player.chart_events:
		if (
			not chart_event.has("lane")
			or not chart_event.has("hit_time")
			or not chart_event.has("spawn_time")
		):
			continue

		var lane: int = int(chart_event["lane"])
		var hit_time: float = float(chart_event["hit_time"])
		var spawn_time: float = float(chart_event["spawn_time"])
		var note_type: String = String(
			chart_event.get("note_type", "tap")
		)

		if lane < 0 or lane >= LANE_COUNT:
			continue

		# 按下事件。
		automatic_events.append({
			"time": hit_time,
			"lane": lane,
			"pressed": true,

			# 防止 Teleport Note 尚未生成时就提前输入。
			"not_before_time": spawn_time
		})

		if note_type == "hold":
			if not chart_event.has("end_time"):
				push_error(
					(
						"AutomaticInputCellController: "
						+ "Hold on lane %d has no end_time."
					)
					% lane
				)
				continue

			# Hold 一直按到 end_time。
			automatic_events.append({
				"time": float(chart_event["end_time"]),
				"lane": lane,
				"pressed": false,
				"not_before_time": -INF
			})
		else:
			automatic_events.append({
				"time": hit_time + tap_press_duration,
				"lane": lane,
				"pressed": false,
				"not_before_time": -INF
			})

	automatic_events.sort_custom(_compare_automatic_events)

	schedule_is_ready = true

	print(
		"AutomaticInputCellController: Prepared ",
		automatic_events.size(),
		" automatic input events."
	)


func _compare_automatic_events(
	event_a: Dictionary,
	event_b: Dictionary
) -> bool:
	var time_a: float = float(event_a["time"])
	var time_b: float = float(event_b["time"])

	if not is_equal_approx(time_a, time_b):
		return time_a < time_b

	var pressed_a: bool = bool(event_a["pressed"])
	var pressed_b: bool = bool(event_b["pressed"])

	# 同一时刻先松开旧音符，再按下新音符。
	if pressed_a != pressed_b:
		return not pressed_a

	return int(event_a["lane"]) < int(event_b["lane"])


func process_automatic_events() -> void:
	var current_time: float = gameplay_clock.get_gameplay_time()

	while next_automatic_event_index < automatic_events.size():
		var automatic_event: Dictionary = (
			automatic_events[next_automatic_event_index]
		)

		var event_time: float = float(automatic_event["time"])
		var is_press: bool = bool(automatic_event["pressed"])

		var trigger_time: float = current_time

		if is_press:
			trigger_time += press_lookahead

		if trigger_time < event_time:
			break

		# 普通音符允许最多提前 press_lookahead。
		# 但不能早于音符实际生成时间。
		if (
			is_press
			and current_time
			< float(automatic_event["not_before_time"])
		):
			break

		execute_automatic_event(automatic_event)
		next_automatic_event_index += 1


func execute_automatic_event(automatic_event: Dictionary) -> void:
	var lane: int = int(automatic_event["lane"])
	var is_press: bool = bool(automatic_event["pressed"])

	if is_press:
		press_lane(lane)
	else:
		release_lane(lane)


func press_lane(lane: int) -> void:
	if lane < 0 or lane >= LANE_COUNT:
		return

	# 同一 Lane 已经按住时不重复判定。
	if lane_pressed_states[lane]:
		return

	lane_pressed_states[lane] = true
	cell_input_controller.call("handle_cell_pressed", lane)

	if print_automatic_inputs:
		print(
			"Automatic press lane ",
			lane,
			" at ",
			gameplay_clock.get_gameplay_time()
		)


func release_lane(lane: int) -> void:
	if lane < 0 or lane >= LANE_COUNT:
		return

	if not lane_pressed_states[lane]:
		return

	lane_pressed_states[lane] = false
	cell_input_controller.call("handle_cell_released", lane)

	if print_automatic_inputs:
		print(
			"Automatic release lane ",
			lane,
			" at ",
			gameplay_clock.get_gameplay_time()
		)


func release_all_lanes() -> void:
	for lane: int in range(LANE_COUNT):
		release_lane(lane)


func reset_automatic_playback() -> void:
	release_all_lanes()

	automatic_events.clear()
	next_automatic_event_index = 0
	schedule_is_ready = false

	call_deferred("_try_build_schedule")


func _on_clock_started() -> void:
	reset_automatic_playback()


func _on_clock_stopped() -> void:
	release_all_lanes()


func _on_clock_finished() -> void:
	release_all_lanes()
