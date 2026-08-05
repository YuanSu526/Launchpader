class_name HoldNoteMotionValidator
extends RefCounted


const POSITION_EPSILON: float = 0.001


var note_motion_controller: NoteMotionController


func _init(controller: NoteMotionController) -> void:
	note_motion_controller = controller


func validate_hold_motion_pair(
	head_motion_plan: Dictionary,
	tail_motion_plan: Dictionary,
	hold_spawn_time: float,
	hit_time: float,
	end_time: float,
	lane: int = -1,
	emit_warnings: bool = true
) -> bool:
	if note_motion_controller == null:
		push_error("HoldMotionValidator: Motion Controller is required.")
		return false

	if end_time <= hit_time:
		push_error("HoldMotionValidator: End Time must be later than Hit Time.")
		return false

	if not note_motion_controller.validate_motion_plan_for_note(
		head_motion_plan,
		hit_time,
		float(head_motion_plan.get("travel_displacement", 0.0))
	):
		push_error("HoldMotionValidator: Head Motion Plan is invalid.")
		return false

	var travel_displacement: float = float(
		head_motion_plan["travel_displacement"]
	)

	if not note_motion_controller.validate_motion_plan_for_note(
		tail_motion_plan,
		end_time,
		travel_displacement
	):
		push_error("HoldMotionValidator: Tail Motion Plan is invalid.")
		return false

	if not is_equal_approx(
		float(tail_motion_plan["travel_displacement"]),
		travel_displacement
	):
		push_error("HoldMotionValidator: Head and Tail lanes do not match.")
		return false

	if not is_equal_approx(
		float(head_motion_plan["spawn_time"]),
		hold_spawn_time
	):
		push_error("HoldMotionValidator: Hold Spawn Time must come from Head.")
		return false

	var check_times: Array[float] = _collect_check_times(
		head_motion_plan,
		tail_motion_plan,
		hold_spawn_time,
		hit_time,
		end_time
	)

	for check_time: float in check_times:
		var post_head: float = _get_head_displacement(
			head_motion_plan,
			check_time,
			hit_time,
			travel_displacement
		)
		var post_tail: float = note_motion_controller.get_hold_note_displacement(
			tail_motion_plan,
			check_time
		)

		if not _is_finite_displacement(post_head, post_tail):
			push_error(
				"HoldMotionValidator: Could not evaluate both endpoints at %.6f."
				% check_time
			)
			return false

		if post_tail > post_head + POSITION_EPSILON:
			_push_crossing_error(lane, check_time, "post-Teleport")
			return false

		var pre_head: float = _get_pre_boundary_displacement(
			head_motion_plan,
			check_time,
			post_head,
			hit_time
		)
		var pre_tail: float = _get_pre_boundary_displacement(
			tail_motion_plan,
			check_time,
			post_tail,
			end_time
		)

		if not _is_finite_displacement(pre_head, pre_tail):
			push_error(
				"HoldMotionValidator: Invalid pre-Teleport position at %.6f."
				% check_time
			)
			return false

		if pre_tail > pre_head + POSITION_EPSILON:
			_push_crossing_error(lane, check_time, "pre-Teleport")
			return false

	if emit_warnings:
		_warn_if_tail_reaches_judgment_early(
			tail_motion_plan,
			check_times,
			end_time,
			travel_displacement,
			lane
		)

	return true


func _collect_check_times(
	head_motion_plan: Dictionary,
	tail_motion_plan: Dictionary,
	hold_spawn_time: float,
	hit_time: float,
	end_time: float
) -> Array[float]:
	var times: Array[float] = [hold_spawn_time, hit_time, end_time]

	_append_plan_boundaries(times, head_motion_plan, hold_spawn_time, end_time)
	_append_plan_boundaries(times, tail_motion_plan, hold_spawn_time, end_time)
	times.sort()

	var unique_times: Array[float] = []

	for time: float in times:
		if time < hold_spawn_time and not is_equal_approx(time, hold_spawn_time):
			continue

		if time > end_time and not is_equal_approx(time, end_time):
			continue

		if unique_times.is_empty() or not is_equal_approx(
			unique_times[unique_times.size() - 1],
			time
		):
			unique_times.append(time)

	return unique_times


func _append_plan_boundaries(
	times: Array[float],
	motion_plan: Dictionary,
	start_time: float,
	end_time: float
) -> void:
	var segments: Array = motion_plan.get(
		"mathematical_segments",
		motion_plan.get("segments", [])
	)
	var teleports: Array = motion_plan.get(
		"mathematical_teleports",
		motion_plan.get("teleports", [])
	)

	for segment_value: Variant in segments:
		var segment: Dictionary = segment_value
		_append_time_if_in_range(
			times,
			float(segment["start_time"]),
			start_time,
			end_time
		)
		_append_time_if_in_range(
			times,
			float(segment["end_time"]),
			start_time,
			end_time
		)

	for teleport_value: Variant in teleports:
		var teleport: Dictionary = teleport_value
		_append_time_if_in_range(
			times,
			float(teleport["time"]),
			start_time,
			end_time
		)


func _append_time_if_in_range(
	times: Array[float],
	time: float,
	start_time: float,
	end_time: float
) -> void:
	if (
		time > start_time
		or is_equal_approx(time, start_time)
	) and (
		time < end_time
		or is_equal_approx(time, end_time)
	):
		times.append(time)


func _get_head_displacement(
	head_motion_plan: Dictionary,
	current_time: float,
	hit_time: float,
	travel_displacement: float
) -> float:
	if current_time >= hit_time or is_equal_approx(current_time, hit_time):
		return travel_displacement

	return note_motion_controller.get_hold_note_displacement(
		head_motion_plan,
		current_time
	)


func _get_pre_boundary_displacement(
	motion_plan: Dictionary,
	time: float,
	fallback_displacement: float,
	endpoint_time: float
) -> float:
	if time > endpoint_time and not is_equal_approx(time, endpoint_time):
		return fallback_displacement

	var teleports: Array = motion_plan.get(
		"mathematical_teleports",
		motion_plan.get("teleports", [])
	)

	for teleport_value: Variant in teleports:
		var teleport: Dictionary = teleport_value

		if is_equal_approx(float(teleport["time"]), time):
			return float(teleport["resolved_before_displacement"])

	return fallback_displacement


func _is_finite_displacement(first: float, second: float) -> bool:
	return (
		is_finite(first)
		and is_finite(second)
		and first != INF
		and second != INF
	)


func _push_crossing_error(
	lane: int,
	time: float,
	boundary_state: String
) -> void:
	push_error(
		(
			"HoldMotionValidator: Tail crosses Head on lane %d at %.6f "
			+ "(%s). Authored data is rejected."
		)
		% [lane, time, boundary_state]
	)


func _warn_if_tail_reaches_judgment_early(
	tail_motion_plan: Dictionary,
	check_times: Array[float],
	end_time: float,
	travel_displacement: float,
	lane: int
) -> void:
	for check_time: float in check_times:
		if check_time >= end_time or is_equal_approx(check_time, end_time):
			continue

		var tail_displacement: float = (
			note_motion_controller.get_hold_note_displacement(
				tail_motion_plan,
				check_time
			)
		)
		var pre_tail_displacement: float = _get_pre_boundary_displacement(
			tail_motion_plan,
			check_time,
			tail_displacement,
			end_time
		)

		if (
			tail_displacement >= travel_displacement - POSITION_EPSILON
			or pre_tail_displacement >= (
				travel_displacement - POSITION_EPSILON
			)
		):
			push_warning(
				(
					"HoldMotionValidator: Tail on lane %d reaches the "
					+ "Judgment Point before End Time at %.6f. The Hold "
					+ "remains legal and still ends at %.6f."
				)
				% [lane, check_time, end_time]
			)
			return
