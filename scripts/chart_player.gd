class_name ChartPlayer
extends Node

@export_category("References")
@export var gameplay_clock: GameplayClock
@export var note_spawner: NoteSpawner

@export_category("Testing")
@export var use_test_chart: bool = true
@export var print_spawn_events: bool = true

@export_category("Chart Timing")
@export var chart_offset: float = 0.0

var chart_events: Array[Dictionary] = []
var next_event_index: int = 0
var is_chart_loaded: bool = false


func _ready() -> void:
	if not validate_references():
		return

	gameplay_clock.clock_started.connect(_on_clock_started)
	gameplay_clock.clock_stopped.connect(_on_clock_stopped)
	gameplay_clock.clock_finished.connect(_on_clock_finished)

	if use_test_chart:
		load_test_chart()

	# This handles the case where GameplayClock starts before
	# ChartPlayer finishes its own _ready().
	if gameplay_clock.is_running:
		start_chart()


func _process(_delta: float) -> void:
	if not is_chart_loaded:
		return

	if not gameplay_clock.can_process_gameplay():
		return

	process_chart_events()


func validate_references() -> bool:
	if gameplay_clock == null:
		push_error("ChartPlayer: Gameplay Clock has not been assigned.")
		return false

	if note_spawner == null:
		push_error("ChartPlayer: Note Spawner has not been assigned.")
		return false

	return true


func load_test_chart() -> void:
	chart_events = [
		create_note_event(0, 3.00),
		create_note_event(3, 3.30),
		create_note_event(12, 3.60),
		create_note_event(15, 3.90),

		create_note_event(0, 4.50),
		create_note_event(15, 4.50),

		create_note_event(3, 5.00),
		create_note_event(12, 5.00),

		create_note_event(0, 5.50),
		create_note_event(3, 5.50),
		create_note_event(12, 5.50),
		create_note_event(15, 5.50),

		create_note_event(5, 6.20),
		create_note_event(6, 6.50),
		create_note_event(9, 6.80),
		create_note_event(10, 7.10),
	]

	sort_chart_events()

	next_event_index = 0
	is_chart_loaded = true

	print(
		"ChartPlayer: Loaded ",
		chart_events.size(),
		" test chart events."
	)


func create_note_event(
	lane: int,
	chart_time: float
) -> Dictionary:
	if note_spawner == null:
		push_error("ChartPlayer: Note Spawner has not been assigned.")
		return {}

	var approach_time: float = note_spawner.get_approach_time(lane)

	if approach_time <= 0.0:
		push_error(
			"ChartPlayer: Invalid approach time for lane %d."
			% lane
		)
		return {}

	var hit_time: float = chart_time + chart_offset
	var spawn_time: float = hit_time - approach_time

	return {
		"lane": lane,
		"chart_time": chart_time,
		"hit_time": hit_time,
		"spawn_time": spawn_time,
		"note_type": "tap",
	}

func sort_chart_events() -> void:
	chart_events.sort_custom(compare_chart_events)


func compare_chart_events(
	event_a: Dictionary,
	event_b: Dictionary
) -> bool:
	var spawn_time_a: float = float(event_a["spawn_time"])
	var spawn_time_b: float = float(event_b["spawn_time"])

	if is_equal_approx(spawn_time_a, spawn_time_b):
		return float(event_a["hit_time"]) < float(event_b["hit_time"])

	return spawn_time_a < spawn_time_b

func start_chart() -> void:
	if not is_chart_loaded:
		push_warning("ChartPlayer: No chart has been loaded.")
		return

	next_event_index = 0

	# Skip events that are already too late when starting from
	# a non-zero music position.
	skip_expired_events()

	print("ChartPlayer: Chart started.")


func process_chart_events() -> void:
	var current_time: float = gameplay_clock.get_gameplay_time()

	while next_event_index < chart_events.size():
		var event: Dictionary = chart_events[next_event_index]

		if not is_valid_note_event(event):
			push_error(
				"ChartPlayer: Invalid event at index %d."
				% next_event_index
			)
			next_event_index += 1
			continue

		var spawn_time: float = float(event["spawn_time"])

		if current_time < spawn_time:
			break

		spawn_event(event)
		next_event_index += 1


func spawn_event(event: Dictionary) -> void:
	var lane: int = int(event["lane"])
	var hit_time: float = float(event["hit_time"])

	note_spawner.spawn_note_at_hit_time(
		lane,
		hit_time
	)

	if print_spawn_events:
		print(
			"ChartPlayer: Spawned chart event. Lane: ",
			lane,
			", Hit time: ",
			hit_time
		)


func skip_expired_events() -> void:
	var current_time: float = gameplay_clock.get_gameplay_time()

	while next_event_index < chart_events.size():
		var event: Dictionary = chart_events[next_event_index]

		if not is_valid_note_event(event):
			next_event_index += 1
			continue

		var hit_time: float = float(event["hit_time"])

		# This event can still potentially be judged.
		if hit_time + NoteJudge.BAD_WINDOW >= current_time:
			break

		next_event_index += 1


func is_valid_note_event(event: Dictionary) -> bool:
	if not event.has("lane"):
		return false

	if not event.has("hit_time"):
		return false

	var lane: int = int(event["lane"])
	var hit_time: float = float(event["hit_time"])

	if lane < 0 or lane > 15:
		return false

	if hit_time < 0.0:
		return false

	return true


func has_finished_chart() -> bool:
	return (
		is_chart_loaded
		and next_event_index >= chart_events.size()
	)


func get_remaining_event_count() -> int:
	if not is_chart_loaded:
		return 0

	return chart_events.size() - next_event_index


func _on_clock_started() -> void:
	start_chart()


func _on_clock_stopped() -> void:
	next_event_index = 0


func _on_clock_finished() -> void:
	print("ChartPlayer: Music finished.")
