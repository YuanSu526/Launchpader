class_name ChartPlayer
extends Node


const CHORD_TIME_QUANTIZATION: float = 0.00001


@export_category("References")
@export var gameplay_clock: GameplayClock
@export var note_spawner: NoteSpawner
@export var note_motion_controller: NoteMotionController
@export var cell_approach_cue_controller: CellApproachCueController

@export_category("Testing")
@export var use_test_chart: bool = true
@export var print_spawn_events: bool = true
@export var test_chart_script: Script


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

	if cell_approach_cue_controller == null:
		push_warning(
			(
				"ChartPlayer: Cell Approach Cue Controller has not "
				+ "been assigned. Notes will play without Approach Cues."
			)
		)

	if use_test_chart:
		load_test_chart()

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
		push_error(
			"ChartPlayer: Gameplay Clock has not been assigned."
		)
		return false

	if note_spawner == null:
		push_error(
			"ChartPlayer: Note Spawner has not been assigned."
		)
		return false

	if note_motion_controller == null:
		push_error(
			"ChartPlayer: Note Motion Controller has not been assigned."
		)
		return false

	return true

func load_test_chart() -> void:
	if test_chart_script == null:
		push_error(
			"ChartPlayer: Test Chart Script has not been assigned."
		)
		return

	if not test_chart_script.has_method("get_chart_events"):
		push_error(
			(
				"ChartPlayer: Test Chart Script must provide "
				+ "get_chart_events()."
			)
		)
		return

	var raw_events_value: Variant = (
		test_chart_script.call("get_chart_events")
	)

	if not (raw_events_value is Array):
		push_error(
			"ChartPlayer: get_chart_events() must return an Array."
		)
		return

	var raw_events: Array[Dictionary] = []

	for event_value: Variant in raw_events_value:
		if not (event_value is Dictionary):
			push_error(
				(
					"ChartPlayer: Test chart contains "
					+ "a non-Dictionary event."
				)
			)
			return

		raw_events.append(event_value)

	if not load_chart_events(raw_events):
		return

	print(
		"ChartPlayer: Loaded ",
		chart_events.size(),
		" test chart events."
	)

func load_chart_events(
	raw_events: Array[Dictionary]
) -> bool:
	if not is_finite(chart_offset):
		push_error(
			"ChartPlayer: Chart Offset must be finite."
		)
		return false

	var speed_was_already_locked: bool = (
		note_motion_controller.is_base_note_speed_locked()
	)

	if not note_motion_controller.lock_base_note_speed():
		push_error(
			"ChartPlayer: Could not lock Base Note Speed."
		)
		return false

	var prepared_events: Array[Dictionary] = []

	for event_index: int in range(raw_events.size()):
		var prepared_event: Dictionary = prepare_note_event(
			raw_events[event_index]
		)

		if prepared_event.is_empty():
			push_error(
				"ChartPlayer: Failed to prepare event at index %d."
				% event_index
			)

			chart_events.clear()
			next_event_index = 0
			is_chart_loaded = false

			if not speed_was_already_locked:
				note_motion_controller.unlock_base_note_speed()

			return false

		prepared_events.append(prepared_event)

	mark_chord_events(prepared_events)

	chart_events = prepared_events
	sort_chart_events()

	next_event_index = 0
	is_chart_loaded = true

	print(
		"ChartPlayer: Loaded chart with locked Base Note Speed ",
		note_motion_controller.get_active_base_note_speed(),
		"."
	)
	return true


func unload_chart() -> void:
	_clear_approach_cues()
	chart_events.clear()
	next_event_index = 0
	is_chart_loaded = false

	note_motion_controller.unlock_base_note_speed()

	print("ChartPlayer: Chart unloaded.")


# Marks Tap Notes and Hold Heads that share the same Hit Time on at least
# two distinct lanes. Chord metadata is runtime-only and does not belong in
# either endpoint's Motion Plan.
func mark_chord_events(events: Array[Dictionary]) -> void:
	var chord_groups: Dictionary = {}

	for event_index: int in range(events.size()):
		var event: Dictionary = events[event_index]

		event["is_chord_note"] = false
		event["chord_size"] = 1

		var hit_time: float = float(event["hit_time"])
		var time_key: int = roundi(
			hit_time / CHORD_TIME_QUANTIZATION
		)
		var event_indices: Array = chord_groups.get(
			time_key,
			[]
		)

		event_indices.append(event_index)
		chord_groups[time_key] = event_indices

	for time_key: Variant in chord_groups:
		var event_indices: Array = chord_groups[time_key]
		var distinct_lanes: Dictionary = {}

		for event_index_value: Variant in event_indices:
			var event_index: int = int(event_index_value)
			var lane: int = int(events[event_index]["lane"])
			distinct_lanes[lane] = true

		var chord_size: int = distinct_lanes.size()

		if chord_size < 2:
			continue

		for marked_index_value: Variant in event_indices:
			var marked_index: int = int(marked_index_value)
			events[marked_index]["is_chord_note"] = true
			events[marked_index]["chord_size"] = chord_size


# Convenience helper for code-created chart events.
# Authored Anchor, Teleport, and Segment times use chart time.
# ChartPlayer applies chart_offset before compiling the runtime Motion Plan.
func create_note_event(
	lane: int,
	chart_time: float,
	authored_motion_plan: Dictionary = {}
) -> Dictionary:
	var raw_event: Dictionary = {
		"lane": lane,
		"chart_time": chart_time,
		"note_type": "tap"
	}

	if not authored_motion_plan.is_empty():
		raw_event["motion_plan"] = authored_motion_plan.duplicate(true)

	return prepare_note_event(raw_event)


# Converts authored chart data into a runtime note event.
#
# No motion_plan:
#   Build a normal constant-speed plan from the player's Base Note Speed.
#
# Authored motion_plan:
#   Read speed-adaptive base_speed_seconds Anchors, speed_scale Segments,
#   and optional delta_base_speed_seconds Teleports. Apply chart_offset,
#   then compile actual velocity, displacement, runtime progress,
#   Teleport deltas, and spawn_time.
func prepare_note_event(
	raw_event: Dictionary
) -> Dictionary:
	if not raw_event.has("lane"):
		push_error(
			"ChartPlayer: Raw Note Event is missing 'lane'."
		)
		return {}

	var lane_value: Variant = raw_event["lane"]

	if not is_finite_numeric_value(lane_value):
		push_error(
			"ChartPlayer: Note Event lane must be finite and numeric."
		)
		return {}

	var lane_float: float = float(lane_value)

	if not is_equal_approx(
		lane_float,
		roundf(lane_float)
	):
		push_error(
			"ChartPlayer: Note Event lane must be a whole number."
		)
		return {}

	var lane: int = int(lane_float)

	if lane < 0 or lane > 15:
		push_error(
			"ChartPlayer: Lane must be between 0 and 15."
		)
		return {}

	var note_type_value: Variant = raw_event.get(
		"note_type",
		"tap"
	)

	if not (note_type_value is String):
		push_error(
			"ChartPlayer: Note Event note_type must be a String."
		)
		return {}

	var note_type: String = String(note_type_value)

	if note_type == "hold":
		return prepare_simple_hold_note_event(
			raw_event,
			lane
		)

	if note_type != "tap":
		push_error(
			"ChartPlayer: Unsupported note_type '%s'."
			% note_type
		)
		return {}

	var hit_time: float = 0.0
	var authored_time_offset: float = 0.0
	var has_chart_time: bool = raw_event.has("chart_time")
	var has_hit_time: bool = raw_event.has("hit_time")

	if not has_chart_time and not has_hit_time:
		push_error(
			(
				"ChartPlayer: Raw Note Event must contain "
				+ "'chart_time' or 'hit_time'."
			)
		)
		return {}

	if has_chart_time:
		var chart_time_value: Variant = raw_event["chart_time"]

		if not is_finite_numeric_value(chart_time_value):
			push_error(
				(
					"ChartPlayer: Note Event chart_time "
					+ "must be finite and numeric."
				)
			)
			return {}

		var chart_time: float = float(chart_time_value)
		hit_time = chart_time + chart_offset
		authored_time_offset = chart_offset

		if not is_finite(hit_time):
			push_error(
				(
					"ChartPlayer: Calculated Hit Time must be finite. "
					+ "Check chart_time and chart_offset."
				)
			)
			return {}

		if has_hit_time:
			var provided_hit_time_value: Variant = raw_event["hit_time"]

			if not is_finite_numeric_value(provided_hit_time_value):
				push_error(
					(
						"ChartPlayer: Note Event hit_time "
						+ "must be finite and numeric."
					)
				)
				return {}

			if not is_equal_approx(
				float(provided_hit_time_value),
				hit_time
			):
				push_error(
					(
						"ChartPlayer: Note Event hit_time does not "
						+ "match chart_time plus chart_offset."
					)
				)
				return {}
	else:
		var hit_time_value: Variant = raw_event["hit_time"]

		if not is_finite_numeric_value(hit_time_value):
			push_error(
				(
					"ChartPlayer: Note Event hit_time "
					+ "must be finite and numeric."
				)
			)
			return {}

		hit_time = float(hit_time_value)

	if hit_time < 0.0:
		push_error(
			"ChartPlayer: Hit Time cannot be negative."
		)
		return {}

	var travel_displacement: float = (
		note_spawner.get_travel_displacement(lane)
	)

	if not is_finite(travel_displacement):
		push_error(
			(
				"ChartPlayer: Travel Displacement for lane %d "
				+ "must be finite."
			)
			% lane
		)
		return {}

	if travel_displacement <= 0.0:
		push_error(
			"ChartPlayer: Invalid Travel Displacement for lane %d."
			% lane
		)
		return {}

	var runtime_motion_plan: Dictionary = {}

	if raw_event.has("motion_plan"):
		var motion_plan_value: Variant = raw_event["motion_plan"]

		if not (motion_plan_value is Dictionary):
			push_error(
				"ChartPlayer: motion_plan must be a Dictionary."
			)
			return {}

		var authored_motion_plan: Dictionary = (
			motion_plan_value.duplicate(true)
		)

		if authored_motion_plan.is_empty():
			push_error(
				"ChartPlayer: Authored Motion Plan cannot be empty."
			)
			return {}

		runtime_motion_plan = (
			note_motion_controller.compile_authored_motion_plan(
				authored_motion_plan,
				hit_time,
				travel_displacement,
				authored_time_offset
			)
		)

		if runtime_motion_plan.is_empty():
			push_error(
				"ChartPlayer: Could not compile Authored Motion Plan."
			)
			return {}
	else:
		runtime_motion_plan = (
			note_motion_controller.build_default_motion_plan(
				hit_time,
				travel_displacement
			)
		)

		if runtime_motion_plan.is_empty():
			push_error(
				"ChartPlayer: Could not build a default Motion Plan."
			)
			return {}

	if not runtime_motion_plan.has("spawn_time"):
		push_error(
			"ChartPlayer: Runtime Motion Plan is missing spawn_time."
		)
		return {}

	var spawn_time_value: Variant = runtime_motion_plan["spawn_time"]

	if not is_finite_numeric_value(spawn_time_value):
		push_error(
			(
				"ChartPlayer: Compiled spawn_time "
				+ "must be finite and numeric."
			)
		)
		return {}

	var spawn_time: float = float(spawn_time_value)

	warn_if_motion_plan_leaves_standard_range(
		runtime_motion_plan,
		lane,
		hit_time
	)

	var earliest_supported_time: float = -gameplay_clock.lead_in_time

	if (
		spawn_time < earliest_supported_time
		and not is_equal_approx(
			spawn_time,
			earliest_supported_time
		)
	):
		push_warning(
			(
				"ChartPlayer: Note spawns before the supported "
				+ "lead-in range. Lane: %d, Spawn time: %.3f, "
				+ "Hit time: %.3f, Earliest supported time: %.3f. "
				+ "The note will still load, but it will be "
				+ "spawned late when gameplay begins."
			)
			% [
				lane,
				spawn_time,
				hit_time,
				earliest_supported_time
			]
		)

	var prepared_event: Dictionary = raw_event.duplicate(true)

	prepared_event["lane"] = lane
	prepared_event["hit_time"] = hit_time
	prepared_event["spawn_time"] = spawn_time
	prepared_event["motion_plan"] = runtime_motion_plan

	if not prepared_event.has("note_type"):
		prepared_event["note_type"] = "tap"

	return prepared_event


# Prepares a complete Hold Event. Head and Tail may independently omit their
# authored plan; only an omitted side receives default constant-speed motion.
func prepare_simple_hold_note_event(
	raw_event: Dictionary,
	lane: int
) -> Dictionary:
	if not raw_event.has("chart_time"):
		push_error(
			"ChartPlayer: Hold Event is missing 'chart_time'."
		)
		return {}

	if not raw_event.has("end_chart_time"):
		push_error(
			"ChartPlayer: Hold Event is missing 'end_chart_time'."
		)
		return {}

	var runtime_only_keys: Array[String] = [
		"hit_time",
		"end_time",
		"hold_spawn_time",
		"hold_despawn_time",
		"spawn_time"
	]

	for runtime_key: String in runtime_only_keys:
		if raw_event.has(runtime_key):
			push_error(
				(
					"ChartPlayer: Hold Event cannot author runtime field "
					+ "'%s'."
				)
				% runtime_key
			)
			return {}

	var unsupported_motion_keys: Array[String] = ["motion_plan"]

	for motion_key: String in unsupported_motion_keys:
		if raw_event.has(motion_key):
			push_error(
				(
					"ChartPlayer: Hold Events do not use the Tap-only "
					+ "field '%s'. Use head_motion_plan and/or "
					+ "tail_motion_plan."
				)
				% motion_key
			)
			return {}

	var deprecated_tick_keys: Array[String] = [
		"tick_interval",
		"tick_times",
		"sustain_ticks"
	]

	for tick_key: String in deprecated_tick_keys:
		if raw_event.has(tick_key):
			push_warning(
				(
					"ChartPlayer: Hold Event on lane %d contains "
					+ "deprecated Sustain Tick field '%s'. The field "
					+ "is ignored."
				)
				% [lane, tick_key]
			)

	var chart_time_value: Variant = raw_event["chart_time"]
	var end_chart_time_value: Variant = raw_event["end_chart_time"]

	if not is_finite_numeric_value(chart_time_value):
		push_error(
			"ChartPlayer: Hold chart_time must be finite and numeric."
		)
		return {}

	if not is_finite_numeric_value(end_chart_time_value):
		push_error(
			"ChartPlayer: Hold end_chart_time must be finite and numeric."
		)
		return {}

	var chart_time: float = float(chart_time_value)
	var end_chart_time: float = float(end_chart_time_value)

	if end_chart_time <= chart_time:
		push_error(
			"ChartPlayer: Hold end_chart_time must be later than chart_time."
		)
		return {}

	var hit_time: float = chart_time + chart_offset
	var end_time: float = end_chart_time + chart_offset

	if not is_finite(hit_time) or not is_finite(end_time):
		push_error(
			"ChartPlayer: Calculated Hold times must be finite."
		)
		return {}

	if hit_time < 0.0:
		push_error(
			"ChartPlayer: Hold Hit Time cannot be negative."
		)
		return {}

	var travel_displacement: float = (
		note_spawner.get_travel_displacement(lane)
	)

	if not is_finite(travel_displacement):
		push_error(
			(
				"ChartPlayer: Hold travel displacement for lane %d "
				+ "must be finite."
			)
			% lane
		)
		return {}

	if travel_displacement <= 0.0:
		push_error(
			"ChartPlayer: Invalid Hold travel displacement for lane %d."
			% lane
		)
		return {}

	var head_runtime_motion_plan: Dictionary = _prepare_hold_endpoint_plan(
		raw_event,
		"head_motion_plan",
		hit_time,
		travel_displacement
	)
	var tail_runtime_motion_plan: Dictionary = _prepare_hold_endpoint_plan(
		raw_event,
		"tail_motion_plan",
		end_time,
		travel_displacement
	)

	if head_runtime_motion_plan.is_empty():
		push_error(
			"ChartPlayer: Could not build the Hold Head Motion Plan."
		)
		return {}

	if tail_runtime_motion_plan.is_empty():
		push_error(
			"ChartPlayer: Could not build the Hold Tail Motion Plan."
		)
		return {}

	var hold_spawn_time: float = float(
		head_runtime_motion_plan["spawn_time"]
	)
	var hold_motion_validator := HoldNoteMotionValidator.new(
		note_motion_controller
	)

	if not hold_motion_validator.validate_hold_motion_pair(
		head_runtime_motion_plan,
		tail_runtime_motion_plan,
		hold_spawn_time,
		hit_time,
		end_time,
		lane,
		true
	):
		push_error(
			"ChartPlayer: Hold Head/Tail Motion Plans are incompatible."
		)
		return {}

	var earliest_supported_time: float = -gameplay_clock.lead_in_time

	if (
		hold_spawn_time < earliest_supported_time
		and not is_equal_approx(
			hold_spawn_time,
			earliest_supported_time
		)
	):
		push_warning(
			(
				"ChartPlayer: Hold Note spawns before the supported "
				+ "lead-in range. Lane: %d, Hold spawn time: %.3f, "
				+ "Hit time: %.3f, Earliest supported time: %.3f. "
				+ "It will spawn late when gameplay begins."
			)
			% [
				lane,
				hold_spawn_time,
				hit_time,
				earliest_supported_time
			]
		)

	var prepared_event: Dictionary = raw_event.duplicate(true)

	prepared_event["lane"] = lane
	prepared_event["note_type"] = "hold"
	prepared_event["hit_time"] = hit_time
	prepared_event["end_time"] = end_time
	prepared_event["hold_spawn_time"] = hold_spawn_time
	prepared_event["hold_despawn_time"] = end_time

	# spawn_time remains the ChartPlayer's generic scheduling key.
	prepared_event["spawn_time"] = hold_spawn_time
	prepared_event["head_motion_plan"] = head_runtime_motion_plan
	prepared_event["tail_motion_plan"] = tail_runtime_motion_plan

	return prepared_event


func _prepare_hold_endpoint_plan(
	raw_event: Dictionary,
	plan_key: String,
	endpoint_time: float,
	travel_displacement: float
) -> Dictionary:
	if not raw_event.has(plan_key):
		return note_motion_controller.build_default_motion_plan(
			endpoint_time,
			travel_displacement
		)

	var plan_value: Variant = raw_event[plan_key]

	if not (plan_value is Dictionary):
		push_error(
			"ChartPlayer: %s must be a Dictionary." % plan_key
		)
		return {}

	var authored_plan: Dictionary = plan_value.duplicate(true)

	if authored_plan.is_empty():
		push_error(
			"ChartPlayer: Authored %s cannot be empty." % plan_key
		)
		return {}

	return note_motion_controller.compile_authored_motion_plan(
		authored_plan,
		endpoint_time,
		travel_displacement,
		chart_offset,
		true
	)


# Leaving the standard progress range is legal. This warning covers only the
# compiled pre-hit path, not the temporary +1.0 Base Speed post-hit movement.
func warn_if_motion_plan_leaves_standard_range(
	motion_plan: Dictionary,
	lane: int,
	hit_time: float
) -> void:
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)
	var minimum_displacement: float = INF
	var maximum_displacement: float = -INF
	var segments: Array = motion_plan["segments"]
	var teleports: Array = motion_plan.get("teleports", [])

	for segment_value: Variant in segments:
		var segment: Dictionary = segment_value
		var start_displacement: float = float(
			segment["start_displacement"]
		)
		var duration: float = (
			float(segment["end_time"])
			- float(segment["start_time"])
		)
		var end_displacement: float = (
			start_displacement
			+ float(segment["velocity"]) * duration
		)

		minimum_displacement = minf(
			minimum_displacement,
			minf(start_displacement, end_displacement)
		)
		maximum_displacement = maxf(
			maximum_displacement,
			maxf(start_displacement, end_displacement)
		)

	for teleport_value: Variant in teleports:
		var teleport: Dictionary = teleport_value
		var before_displacement: float = float(
			teleport["resolved_before_displacement"]
		)
		var after_displacement: float = float(
			teleport["resolved_after_displacement"]
		)

		minimum_displacement = minf(
			minimum_displacement,
			minf(before_displacement, after_displacement)
		)
		maximum_displacement = maxf(
			maximum_displacement,
			maxf(before_displacement, after_displacement)
		)

	if minimum_displacement < -NoteMotionValidator.POSITION_EPSILON:
		push_warning(
			(
				"ChartPlayer: Note travels behind the Spawn Point "
				+ "(progress < 0.0). Lane: %d, Hit time: %.3f, "
				+ "Minimum progress: %.6f. This is legal and "
				+ "the note will still load."
			)
			% [
				lane,
				hit_time,
				minimum_displacement / travel_displacement
			]
		)

	if (
		maximum_displacement
		> travel_displacement + NoteMotionValidator.POSITION_EPSILON
	):
		push_warning(
			(
				"ChartPlayer: Note travels beyond the Judgment Point "
				+ "(progress > 1.0). Lane: %d, Hit time: %.3f, "
				+ "Maximum progress: %.6f. This is legal and "
				+ "the note will still load."
			)
			% [
				lane,
				hit_time,
				maximum_displacement / travel_displacement
			]
		)


func sort_chart_events() -> void:
	chart_events.sort_custom(compare_chart_events)


func compare_chart_events(
	event_a: Dictionary,
	event_b: Dictionary
) -> bool:
	var spawn_time_a: float = float(event_a["spawn_time"])
	var spawn_time_b: float = float(event_b["spawn_time"])

	if is_equal_approx(spawn_time_a, spawn_time_b):
		return (
			float(event_a["hit_time"])
			< float(event_b["hit_time"])
		)

	return spawn_time_a < spawn_time_b


func start_chart() -> void:
	if not is_chart_loaded:
		push_warning(
			"ChartPlayer: No chart has been loaded."
		)
		return

	_clear_approach_cues()
	next_event_index = 0
	skip_expired_events()
	_register_chart_approach_cues()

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
	var note_type: String = String(
		event.get("note_type", "tap")
	)
	var is_chord_note: bool = bool(
		event.get("is_chord_note", false)
	)

	if note_type == "hold":
		var head_motion_plan: Dictionary = event[
			"head_motion_plan"
		]
		var tail_motion_plan: Dictionary = event[
			"tail_motion_plan"
		]

		var spawned_hold_note := (
			note_spawner.spawn_hold_note_from_motion_plans(
				lane,
				head_motion_plan,
				tail_motion_plan,
				is_chord_note
			) as HoldNoteMoving
		)
		_bind_event_approach_cue(event, spawned_hold_note)

		if print_spawn_events:
			print(
				"ChartPlayer: Spawned Hold Event. Lane: ",
				lane,
				", Hold spawn time: ",
				event["hold_spawn_time"],
				", Hit time: ",
				event["hit_time"],
				", End time: ",
				event["end_time"]
			)

		return

	var motion_plan: Dictionary = event["motion_plan"]

	var spawned_note := (
		note_spawner.spawn_note_from_motion_plan(
			lane,
			motion_plan,
			is_chord_note
		) as MovingNote
	)
	_bind_event_approach_cue(event, spawned_note)

	if print_spawn_events:
		var segments: Array = motion_plan["segments"]
		var anchors: Array = motion_plan.get("anchors", [])
		var teleports: Array = motion_plan.get("teleports", [])

		print(
			"ChartPlayer: Spawned chart event. Lane: ",
			lane,
			", Spawn time: ",
			motion_plan["spawn_time"],
			", Hit time: ",
			motion_plan["hit_time"],
			", Segment count: ",
			segments.size(),
			", Anchor count: ",
			anchors.size(),
			", Teleport count: ",
			teleports.size()
		)


func skip_expired_events() -> void:
	var current_time: float = gameplay_clock.get_gameplay_time()

	while next_event_index < chart_events.size():
		var event: Dictionary = chart_events[next_event_index]

		if not is_valid_note_event(event):
			next_event_index += 1
			continue

		var note_type: String = String(
			event.get("note_type", "tap")
		)

		if note_type == "hold":
			var end_time: float = float(event["end_time"])

			if end_time > current_time:
				break

			next_event_index += 1
			continue

		var hit_time: float = float(event["hit_time"])

		if hit_time + NoteJudge.BAD_WINDOW >= current_time:
			break

		next_event_index += 1


# Runtime check only. Full Motion Plan validation happens while loading.
func is_valid_note_event(
	event: Dictionary
) -> bool:
	var note_type_value: Variant = event.get(
		"note_type",
		"tap"
	)

	if not (note_type_value is String):
		return false

	var note_type: String = String(note_type_value)

	if note_type == "hold":
		return is_valid_hold_note_event(event)

	if note_type != "tap":
		return false

	var required_keys: Array[String] = [
		"lane",
		"hit_time",
		"spawn_time",
		"motion_plan"
	]

	for key: String in required_keys:
		if not event.has(key):
			return false

	if not is_finite_numeric_value(event["lane"]):
		return false

	if not is_finite_numeric_value(event["hit_time"]):
		return false

	if not is_finite_numeric_value(event["spawn_time"]):
		return false

	var lane_float: float = float(event["lane"])

	if not is_equal_approx(
		lane_float,
		roundf(lane_float)
	):
		return false

	var lane: int = int(lane_float)
	var hit_time: float = float(event["hit_time"])
	var spawn_time: float = float(event["spawn_time"])
	var motion_plan_value: Variant = event["motion_plan"]

	if lane < 0 or lane > 15:
		return false

	if hit_time < 0.0:
		return false

	if not (motion_plan_value is Dictionary):
		return false

	var motion_plan: Dictionary = motion_plan_value

	if motion_plan.is_empty():
		return false

	if not motion_plan.has("hit_time"):
		return false

	if not motion_plan.has("spawn_time"):
		return false

	if not is_finite_numeric_value(motion_plan["hit_time"]):
		return false

	if not is_finite_numeric_value(motion_plan["spawn_time"]):
		return false

	if not is_equal_approx(
		float(motion_plan["hit_time"]),
		hit_time
	):
		return false

	if not is_equal_approx(
		float(motion_plan["spawn_time"]),
		spawn_time
	):
		return false

	return true


func is_valid_hold_note_event(event: Dictionary) -> bool:
	var required_keys: Array[String] = [
		"lane",
		"hit_time",
		"end_time",
		"hold_spawn_time",
		"hold_despawn_time",
		"spawn_time",
		"head_motion_plan",
		"tail_motion_plan"
	]

	for key: String in required_keys:
		if not event.has(key):
			return false

	var numeric_keys: Array[String] = [
		"lane",
		"hit_time",
		"end_time",
		"hold_spawn_time",
		"hold_despawn_time",
		"spawn_time"
	]

	for key: String in numeric_keys:
		if not is_finite_numeric_value(event[key]):
			return false

	var lane_float: float = float(event["lane"])

	if not is_equal_approx(lane_float, roundf(lane_float)):
		return false

	var lane: int = int(lane_float)
	var hit_time: float = float(event["hit_time"])
	var end_time: float = float(event["end_time"])
	var hold_spawn_time: float = float(event["hold_spawn_time"])

	if lane < 0 or lane > 15:
		return false

	if hit_time < 0.0 or end_time <= hit_time:
		return false

	if not is_equal_approx(
		float(event["spawn_time"]),
		hold_spawn_time
	):
		return false

	if not is_equal_approx(
		float(event["hold_despawn_time"]),
		end_time
	):
		return false

	if not (event["head_motion_plan"] is Dictionary):
		return false

	if not (event["tail_motion_plan"] is Dictionary):
		return false

	var head_plan: Dictionary = event["head_motion_plan"]
	var tail_plan: Dictionary = event["tail_motion_plan"]

	if head_plan.is_empty() or tail_plan.is_empty():
		return false

	if not head_plan.has("hit_time") or not head_plan.has("spawn_time"):
		return false

	if not tail_plan.has("hit_time") or not tail_plan.has("spawn_time"):
		return false

	if not is_finite_numeric_value(head_plan["hit_time"]):
		return false

	if not is_finite_numeric_value(head_plan["spawn_time"]):
		return false

	if not is_finite_numeric_value(tail_plan["hit_time"]):
		return false

	if not is_finite_numeric_value(tail_plan["spawn_time"]):
		return false

	if not is_equal_approx(float(head_plan["hit_time"]), hit_time):
		return false

	if not is_equal_approx(float(tail_plan["hit_time"]), end_time):
		return false

	if not is_equal_approx(
		float(head_plan["spawn_time"]),
		hold_spawn_time
	):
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
	_clear_approach_cues()
	next_event_index = 0


func _on_clock_finished() -> void:
	_clear_approach_cues()
	print("ChartPlayer: Music finished.")


func _register_chart_approach_cues() -> void:
	if not is_instance_valid(cell_approach_cue_controller):
		return

	var current_time: float = gameplay_clock.get_gameplay_time()

	for event_index: int in range(chart_events.size()):
		var event: Dictionary = chart_events[event_index]
		event["_approach_cue_id"] = -1
		chart_events[event_index] = event

		if not is_valid_note_event(event):
			continue

		var hit_time: float = float(event["hit_time"])

		if (
			current_time
			> hit_time + cell_approach_cue_controller.cue_fade_time
		):
			continue

		event["_approach_cue_id"] = (
			cell_approach_cue_controller.register_event(event)
		)
		chart_events[event_index] = event


func _bind_event_approach_cue(
	event: Dictionary,
	note: Node
) -> void:
	if not is_instance_valid(cell_approach_cue_controller):
		return

	var cue_id: int = int(event.get("_approach_cue_id", -1))

	if cue_id < 0:
		return

	if note == null:
		cell_approach_cue_controller.resolve_note(cue_id, false)
		return

	if not note.has_method("bind_approach_cue"):
		cell_approach_cue_controller.resolve_note(cue_id, false)
		push_warning(
			(
				"ChartPlayer: Spawned note does not provide "
				+ "bind_approach_cue()."
			)
		)
		return

	note.call(
		"bind_approach_cue",
		cell_approach_cue_controller,
		cue_id
	)


func _clear_approach_cues() -> void:
	if is_instance_valid(cell_approach_cue_controller):
		cell_approach_cue_controller.clear_registered_notes(false)


func is_finite_numeric_value(
	value: Variant
) -> bool:
	if not (
		value is int
		or value is float
	):
		return false

	return is_finite(float(value))
