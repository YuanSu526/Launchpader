class_name NoteMotionController
extends Node


@export_category("Base Motion")

const WORLD_SPEED_MULTIPLIER: float = 3.0

@export_range(1.0, 15.0, 0.1)
var base_note_speed: float = 4.0


var _locked_base_note_speed: float = 0.0
var _is_base_note_speed_locked: bool = false

var _compiler: NoteMotionCompiler
var _validator: NoteMotionValidator


func _init() -> void:
	_validator = NoteMotionValidator.new()
	_compiler = NoteMotionCompiler.new(_validator)

func _ready() -> void:
	validate_settings()

func lock_base_note_speed() -> bool:
	if _is_base_note_speed_locked:
		return true

	if not validate_settings():
		return false

	_locked_base_note_speed = (
		base_note_speed * WORLD_SPEED_MULTIPLIER - 1
	)
	_is_base_note_speed_locked = true

	print(
		"NoteMotionController: Locked Base Note Speed at ",
		_locked_base_note_speed,
		"."
	)
	return true


func unlock_base_note_speed() -> void:
	if not _is_base_note_speed_locked:
		return

	_is_base_note_speed_locked = false
	_locked_base_note_speed = 0.0

	print("NoteMotionController: Unlocked Base Note Speed.")


func is_base_note_speed_locked() -> bool:
	return _is_base_note_speed_locked


func get_active_base_note_speed() -> float:
	if _is_base_note_speed_locked:
		return _locked_base_note_speed

	return base_note_speed * WORLD_SPEED_MULTIPLIER - 1


func validate_settings() -> bool:
	var active_base_note_speed: float = get_active_base_note_speed()

	if not is_finite(active_base_note_speed):
		push_error(
			"NoteMotionController: Base Note Speed must be finite."
		)
		return false

	if active_base_note_speed <= 0.0:
		push_error(
			"NoteMotionController: Base Note Speed must be greater than 0."
		)
		return false

	return true


# ================================================================
# Default Motion Plan
# ================================================================

func get_approach_time(
	travel_displacement: float
) -> float:
	if not validate_settings():
		return 0.0

	if not is_finite(travel_displacement):
		push_error(
			"NoteMotionController: Travel Displacement must be finite."
		)
		return 0.0

	if travel_displacement <= 0.0:
		push_error(
			(
				"NoteMotionController: Travel Displacement "
				+ "must be greater than 0."
			)
		)
		return 0.0

	return travel_displacement / get_active_base_note_speed()

func build_default_motion_plan(
	hit_time: float,
	travel_displacement: float
) -> Dictionary:
	if not validate_settings():
		return {}

	if not is_finite(hit_time):
		push_error(
			"NoteMotionController: Hit Time must be finite."
		)
		return {}

	if hit_time < 0.0:
		push_error(
			"NoteMotionController: Hit Time cannot be negative."
		)
		return {}

	if not is_finite(travel_displacement):
		push_error(
			"NoteMotionController: Travel Displacement must be finite."
		)
		return {}

	if travel_displacement <= 0.0:
		push_error(
			(
				"NoteMotionController: Travel Displacement "
				+ "must be greater than 0."
			)
		)
		return {}

	var approach_time: float = get_approach_time(
		travel_displacement
	)

	if approach_time <= 0.0:
		push_error(
			(
				"NoteMotionController: Could not calculate "
				+ "a valid Approach Time."
			)
		)
		return {}

	var spawn_time: float = hit_time - approach_time

	var default_segment: Dictionary = {
		"start_time": spawn_time,
		"end_time": hit_time,
		"start_displacement": 0.0,
		"velocity": get_active_base_note_speed(),
		"speed_scale": 1.0
	}

	var motion_plan: Dictionary = {
		"spawn_time": spawn_time,
		"hit_time": hit_time,
		"travel_displacement": travel_displacement,
		"segments": [default_segment],
		"teleports": [],
		"anchors": [
			{
				"time": hit_time,
				"base_speed_seconds": 0.0,
				"resolved_displacement": travel_displacement,
				"resolved_progress": 1.0
			}
		]
	}

	if not _validator.validate_motion_plan(
		motion_plan,
		get_active_base_note_speed()
	):
		push_error(
			(
				"NoteMotionController: Failed to build "
				+ "a valid default Motion Plan."
			)
		)
		return {}

	return motion_plan


# ================================================================
# Authored Motion Plan Compilation
# ================================================================

# This Node remains the single public entry point used by ChartPlayer,
# NoteSpawner, and MovingNote. Compiler and Validator are plain helper classes.

func compile_authored_motion_plan(
	authored_motion_plan: Dictionary,
	hit_time: float,
	travel_displacement: float,
	time_offset: float = 0.0,
	preserve_mathematical_path: bool = false
) -> Dictionary:
	if not validate_settings():
		return {}

	if not is_finite(hit_time):
		push_error(
			"NoteMotionController: Hit Time must be finite."
		)
		return {}

	if hit_time < 0.0:
		push_error(
			"NoteMotionController: Hit Time cannot be negative."
		)
		return {}

	if not is_finite(travel_displacement):
		push_error(
			"NoteMotionController: Travel Displacement must be finite."
		)
		return {}

	if travel_displacement <= 0.0:
		push_error(
			(
				"NoteMotionController: Travel Displacement "
				+ "must be greater than 0."
			)
		)
		return {}

	return _compiler.compile(
		authored_motion_plan,
		hit_time,
		travel_displacement,
		get_active_base_note_speed(),
		time_offset,
		preserve_mathematical_path
	)


# ================================================================
# Runtime Motion Evaluation
# ================================================================

# Runtime Motion Plans are validated before gameplay. These functions
# intentionally avoid full validation on every frame.

func _get_displacement_from_segments(
	segments: Array,
	current_time: float
) -> float:
	for segment_index: int in range(segments.size()):
		var segment: Dictionary = segments[segment_index]
		var start_time: float = float(segment["start_time"])
		var end_time: float = float(segment["end_time"])
		var is_last_segment: bool = (
			segment_index == segments.size() - 1
		)
		var contains_time: bool = (
			current_time >= start_time
			and (
				current_time < end_time
				or (
					is_last_segment
					and current_time <= end_time
				)
			)
		)

		if not contains_time:
			continue

		return (
			float(segment["start_displacement"])
			+ float(segment["velocity"])
			* (current_time - start_time)
		)

	return INF


func get_note_displacement(
	motion_plan: Dictionary,
	current_time: float
) -> float:
	var spawn_time: float = float(
		motion_plan["spawn_time"]
	)
	var hit_time: float = float(
		motion_plan["hit_time"]
	)
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)

	if current_time < spawn_time:
		return 0.0

	# Temporary Stage 2 behavior:
	# At and after hit_time, continue forward at Base Note Speed.
	if current_time >= hit_time:
		return (
			travel_displacement
			+ get_active_base_note_speed() * (current_time - hit_time)
		)

	var segments: Array = motion_plan["segments"]
	var displacement: float = _get_displacement_from_segments(
		segments,
		current_time
	)

	if displacement != INF:
		return displacement

	push_error(
		(
			"NoteMotionController: No Motion Segment contains "
			+ "current time %.6f."
		)
		% current_time
	)
	return 0.0

func get_note_progress(
	motion_plan: Dictionary,
	current_time: float
) -> float:
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)
	var current_displacement: float = get_note_displacement(
		motion_plan,
		current_time
	)

	return current_displacement / travel_displacement


# Hold endpoints share Head's spawn time. This evaluator can therefore read
# the complete authored mathematical path before an endpoint's own visible
# spawn_time. If the shared time is earlier than the first authored Segment,
# the specification's default +1.0 pre-extension is used.
func get_hold_note_displacement(
	motion_plan: Dictionary,
	current_time: float
) -> float:
	if motion_plan.is_empty() or not is_finite(current_time):
		return INF

	var endpoint_time: float = float(motion_plan["hit_time"])
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)

	if current_time >= endpoint_time or is_equal_approx(
		current_time,
		endpoint_time
	):
		return travel_displacement

	var segments_value: Variant = motion_plan.get(
		"mathematical_segments",
		motion_plan.get("segments", [])
	)
	var teleports_value: Variant = motion_plan.get(
		"mathematical_teleports",
		motion_plan.get("teleports", [])
	)

	if not (segments_value is Array) or not (teleports_value is Array):
		return INF

	var segments: Array = segments_value
	var teleports: Array = teleports_value

	if segments.is_empty():
		return INF

	var first_segment: Dictionary = segments[0]
	var first_start_time: float = float(first_segment["start_time"])

	if current_time < first_start_time and not is_equal_approx(
		current_time,
		first_start_time
	):
		var first_pre_teleport_displacement: float = float(
			first_segment["start_displacement"]
		)

		for teleport_value: Variant in teleports:
			var teleport: Dictionary = teleport_value

			if is_equal_approx(
				float(teleport["time"]),
				first_start_time
			):
				first_pre_teleport_displacement = float(
					teleport["resolved_before_displacement"]
				)
				break

		return (
			first_pre_teleport_displacement
			- get_active_base_note_speed()
			* (first_start_time - current_time)
		)

	return _get_displacement_from_segments(
		segments,
		current_time
	)


func get_hold_note_progress(
	motion_plan: Dictionary,
	current_time: float
) -> float:
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)
	var displacement: float = get_hold_note_displacement(
		motion_plan,
		current_time
	)

	if displacement == INF:
		return INF

	return displacement / travel_displacement


# ================================================================
# Runtime Motion Plan Validation
# ================================================================

func validate_motion_plan(
	motion_plan: Dictionary
) -> bool:
	return _validator.validate_motion_plan(
		motion_plan,
		get_active_base_note_speed()
	)

func validate_motion_plan_for_note(
	motion_plan: Dictionary,
	expected_hit_time: float,
	expected_travel_displacement: float
) -> bool:
	return _validator.validate_motion_plan_for_note(
		motion_plan,
		expected_hit_time,
		expected_travel_displacement,
		get_active_base_note_speed()
	)
