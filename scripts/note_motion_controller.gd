class_name NoteMotionController
extends Node


@export_category("Base Motion")

@export_range(0.5, 30.0, 0.5)
var base_note_speed: float = 12.0


func _ready() -> void:
	validate_settings()


func validate_settings() -> bool:
	if base_note_speed <= 0.0:
		push_error(
			"NoteMotionController: Base Note Speed must be greater than 0."
		)
		return false

	return true


# ================================================================
# Default motion plan
# ================================================================

func get_approach_time(travel_displacement: float) -> float:
	if base_note_speed <= 0.0:
		push_error(
			"NoteMotionController: Base Note Speed must be greater than 0."
		)
		return 0.0

	if travel_displacement <= 0.0:
		push_error(
			"NoteMotionController: Travel Displacement must be greater than 0."
		)
		return 0.0

	return travel_displacement / base_note_speed


func build_default_motion_plan(
	hit_time: float,
	travel_displacement: float
) -> Dictionary:
	if not validate_settings():
		return {}

	if hit_time < 0.0:
		push_error(
			"NoteMotionController: Hit Time cannot be negative."
		)
		return {}

	if travel_displacement <= 0.0:
		push_error(
			"NoteMotionController: Travel Displacement must be greater than 0."
		)
		return {}

	var approach_time: float = get_approach_time(
		travel_displacement
	)

	if approach_time <= 0.0:
		push_error(
			"NoteMotionController: Could not calculate a valid Approach Time."
		)
		return {}

	var spawn_time: float = hit_time - approach_time

	var default_segment: Dictionary = {
		"start_time": spawn_time,
		"end_time": hit_time,
		"start_displacement": 0.0,
		"velocity": base_note_speed
	}

	var motion_plan: Dictionary = {
		"spawn_time": spawn_time,
		"hit_time": hit_time,
		"travel_displacement": travel_displacement,
		"segments": [default_segment]
	}

	if not validate_motion_plan(motion_plan):
		push_error(
			"NoteMotionController: Failed to build a valid default Motion Plan."
		)
		return {}

	return motion_plan


# ================================================================
# Motion evaluation
# ================================================================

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

	if current_time <= spawn_time:
		return 0.0

	# Temporary Stage 2 behavior:
	# after hit_time, the note continues past the judgment surface
	# at the base note speed.
	if current_time >= hit_time:
		var time_after_hit: float = current_time - hit_time

		return (
			travel_displacement
			+ base_note_speed * time_after_hit
		)

	var segments: Array = motion_plan["segments"]

	for segment_index: int in range(segments.size()):
		var segment: Dictionary = segments[segment_index]

		var start_time: float = float(
			segment["start_time"]
		)

		var end_time: float = float(
			segment["end_time"]
		)

		# Use a half-open interval for every segment except the last:
		# [start_time, end_time)
		#
		# At the exact boundary, the next segment takes control.
		# This allows a new segment to intentionally teleport the note
		# through a different start_displacement.
		var is_last_segment: bool = (
			segment_index == segments.size() - 1
		)

		var contains_current_time: bool = (
			current_time >= start_time
			and (
				current_time < end_time
				or (
					is_last_segment
					and current_time <= end_time
				)
			)
		)

		if not contains_current_time:
			continue

		var elapsed_time: float = (
			current_time - start_time
		)

		var start_displacement: float = float(
			segment["start_displacement"]
		)

		var velocity: float = float(
			segment["velocity"]
		)

		return (
			start_displacement
			+ velocity * elapsed_time
		)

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


# ================================================================
# Motion plan validation
# ================================================================

func validate_motion_plan_for_note(
	motion_plan: Dictionary,
	expected_hit_time: float,
	expected_travel_displacement: float
) -> bool:
	if not validate_motion_plan(motion_plan):
		return false

	var planned_hit_time: float = float(
		motion_plan["hit_time"]
	)

	if not is_equal_approx(
		planned_hit_time,
		expected_hit_time
	):
		push_error(
			(
				"NoteMotionController: Motion Plan Hit Time %.6f "
				+ "does not match Note Hit Time %.6f."
			)
			% [
				planned_hit_time,
				expected_hit_time
			]
		)
		return false

	var planned_travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)

	if not is_equal_approx(
		planned_travel_displacement,
		expected_travel_displacement
	):
		push_error(
			(
				"NoteMotionController: Motion Plan Travel Displacement "
				+ "%.6f does not match Lane Travel Displacement %.6f."
			)
			% [
				planned_travel_displacement,
				expected_travel_displacement
			]
		)
		return false

	return true


func validate_motion_plan(
	motion_plan: Dictionary
) -> bool:
	if motion_plan.is_empty():
		push_error(
			"NoteMotionController: Motion Plan cannot be empty."
		)
		return false

	if not validate_motion_plan_keys(motion_plan):
		return false

	var spawn_time: float = float(
		motion_plan["spawn_time"]
	)

	var hit_time: float = float(
		motion_plan["hit_time"]
	)

	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)

	var segments_value: Variant = motion_plan["segments"]

	if hit_time <= spawn_time:
		push_error(
			(
				"NoteMotionController: Hit Time must be later "
				+ "than Spawn Time."
			)
		)
		return false

	if travel_displacement <= 0.0:
		push_error(
			(
				"NoteMotionController: Travel Displacement "
				+ "must be greater than 0."
			)
		)
		return false

	if not segments_value is Array:
		push_error(
			"NoteMotionController: Segments must be an Array."
		)
		return false

	var segments: Array = segments_value

	if segments.is_empty():
		push_error(
			"NoteMotionController: Motion Plan must contain a segment."
		)
		return false

	for segment_index: int in range(segments.size()):
		var segment_value: Variant = segments[segment_index]

		if not segment_value is Dictionary:
			push_error(
				(
					"NoteMotionController: Segment %d "
					+ "must be a Dictionary."
				)
				% segment_index
			)
			return false

		var segment: Dictionary = segment_value

		if not validate_segment(
			segment,
			segment_index
		):
			return false

	if not validate_segment_time_continuity(
		segments,
		spawn_time,
		hit_time
	):
		return false

	return true


func validate_motion_plan_keys(
	motion_plan: Dictionary
) -> bool:
	var required_keys: Array[String] = [
		"spawn_time",
		"hit_time",
		"travel_displacement",
		"segments"
	]

	for key: String in required_keys:
		if motion_plan.has(key):
			continue

		push_error(
			(
				"NoteMotionController: Motion Plan "
				+ "is missing key '%s'."
			)
			% key
		)

		return false

	return true


func validate_segment(
	segment: Dictionary,
	segment_index: int
) -> bool:
	var required_keys: Array[String] = [
		"start_time",
		"end_time",
		"start_displacement",
		"velocity"
	]

	for key: String in required_keys:
		if segment.has(key):
			continue

		push_error(
			(
				"NoteMotionController: Segment %d "
				+ "is missing key '%s'."
			)
			% [segment_index, key]
		)

		return false

	var start_time: float = float(
		segment["start_time"]
	)

	var end_time: float = float(
		segment["end_time"]
	)

	if end_time <= start_time:
		push_error(
			(
				"NoteMotionController: Segment %d "
				+ "must have a positive duration."
			)
			% segment_index
		)

		return false

	return true


func validate_segment_time_continuity(
	segments: Array,
	spawn_time: float,
	hit_time: float
) -> bool:
	var first_segment: Dictionary = segments[0]

	var first_start_time: float = float(
		first_segment["start_time"]
	)

	if not is_equal_approx(
		first_start_time,
		spawn_time
	):
		push_error(
			(
				"NoteMotionController: The first segment "
				+ "must begin at Spawn Time."
			)
		)
		return false

	for segment_index: int in range(
		segments.size() - 1
	):
		var current_segment: Dictionary = (
			segments[segment_index]
		)

		var next_segment: Dictionary = (
			segments[segment_index + 1]
		)

		var current_end_time: float = float(
			current_segment["end_time"]
		)

		var next_start_time: float = float(
			next_segment["start_time"]
		)

		if is_equal_approx(
			current_end_time,
			next_start_time
		):
			continue

		push_error(
			(
				"NoteMotionController: Segment %d ends at %.6f, "
				+ "but Segment %d begins at %.6f. "
				+ "Motion Segment times must be continuous."
			)
			% [
				segment_index,
				current_end_time,
				segment_index + 1,
				next_start_time
			]
		)

		return false

	var last_segment: Dictionary = (
		segments[segments.size() - 1]
	)

	var last_end_time: float = float(
		last_segment["end_time"]
	)

	if not is_equal_approx(
		last_end_time,
		hit_time
	):
		push_error(
			(
				"NoteMotionController: The final segment "
				+ "must end at Hit Time."
			)
		)
		return false

	return true
