class_name NoteMotionValidator
extends RefCounted


const POSITION_EPSILON: float = 0.001


# ================================================================
# Authored Motion Plan Validation
# ================================================================

func validate_authored_motion_plan(
	authored_motion_plan: Dictionary,
	hit_time: float
) -> bool:
	if not authored_motion_plan.has("anchors"):
		push_error(
			"NoteMotionController: Authored Motion Plan is missing 'anchors'."
		)
		return false

	if not authored_motion_plan.has("teleports"):
		push_error(
			"NoteMotionController: Authored Motion Plan is missing 'teleports'."
		)
		return false

	if not authored_motion_plan.has("segments"):
		push_error(
			"NoteMotionController: Authored Motion Plan is missing 'segments'."
		)
		return false

	var anchors_value: Variant = authored_motion_plan["anchors"]
	var teleports_value: Variant = authored_motion_plan["teleports"]
	var segments_value: Variant = authored_motion_plan["segments"]

	if not (anchors_value is Array):
		push_error(
			"NoteMotionController: Authored anchors must be an Array."
		)
		return false

	if not (teleports_value is Array):
		push_error(
			"NoteMotionController: Authored teleports must be an Array."
		)
		return false

	if not (segments_value is Array):
		push_error(
			"NoteMotionController: Authored segments must be an Array."
		)
		return false

	var anchors: Array = anchors_value
	var teleports: Array = teleports_value
	var segments: Array = segments_value

	if segments.is_empty():
		push_error(
			"NoteMotionController: Authored Motion Plan needs a Segment."
		)
		return false

	for segment_index: int in range(segments.size()):
		var segment_value: Variant = segments[segment_index]

		if not (segment_value is Dictionary):
			push_error(
				"NoteMotionController: Authored Segment %d must be a Dictionary."
				% segment_index
			)
			return false

		var segment: Dictionary = segment_value
		var required_keys: Array[String] = [
			"start_time",
			"end_time",
			"speed_scale"
		]

		for key: String in required_keys:
			if not segment.has(key):
				push_error(
					(
						"NoteMotionController: Authored Segment %d "
						+ "is missing '%s'."
					)
					% [segment_index, key]
				)
				return false

			if not is_numeric_value(segment[key]):
				push_error(
					(
						"NoteMotionController: Authored Segment %d "
						+ "key '%s' must be finite and numeric."
					)
					% [segment_index, key]
				)
				return false

		var start_time: float = float(segment["start_time"])
		var end_time: float = float(segment["end_time"])

		if end_time <= start_time:
			push_error(
				"NoteMotionController: Authored Segments need positive duration."
			)
			return false

	for segment_index: int in range(segments.size() - 1):
		var current_segment: Dictionary = segments[segment_index]
		var next_segment: Dictionary = segments[segment_index + 1]

		if not is_equal_approx(
			float(current_segment["end_time"]),
			float(next_segment["start_time"])
		):
			push_error(
				(
					"NoteMotionController: Authored Segment times "
					+ "must be continuous."
				)
			)
			return false

	var first_segment: Dictionary = segments[0]
	var last_segment: Dictionary = segments[segments.size() - 1]
	var authored_start_time: float = float(first_segment["start_time"])

	if not is_equal_approx(
		float(last_segment["end_time"]),
		hit_time
	):
		push_error(
			(
				"NoteMotionController: The final authored Segment "
				+ "must end at Hit Time."
			)
		)
		return false

	var previous_anchor_time: float = -INF

	for anchor_index: int in range(anchors.size()):
		var anchor_value: Variant = anchors[anchor_index]

		if not (anchor_value is Dictionary):
			push_error(
				"NoteMotionController: Anchor %d must be a Dictionary."
				% anchor_index
			)
			return false

		var anchor: Dictionary = anchor_value

		if not anchor.has("time") or not is_numeric_value(anchor["time"]):
			push_error(
				"NoteMotionController: Anchor %d needs a finite numeric time."
				% anchor_index
			)
			return false

		if anchor.has("progress"):
			push_error(
				(
					"NoteMotionController: Anchor %d cannot contain "
					+ "authored 'progress'. Use 'base_speed_seconds'."
				)
				% anchor_index
			)
			return false

		if not anchor.has("base_speed_seconds"):
			push_error(
				(
					"NoteMotionController: Anchor %d is missing "
					+ "'base_speed_seconds'."
				)
				% anchor_index
			)
			return false

		if not is_numeric_value(anchor["base_speed_seconds"]):
			push_error(
				(
					"NoteMotionController: Anchor %d base_speed_seconds "
					+ "must be finite and numeric."
				)
				% anchor_index
			)
			return false

		var anchor_time: float = float(anchor["time"])

		if anchor_time <= previous_anchor_time:
			push_error(
				"NoteMotionController: Anchor times must be strictly increasing."
			)
			return false

		if anchor_time < authored_start_time and not is_equal_approx(
			anchor_time,
			authored_start_time
		):
			push_error(
				(
					"NoteMotionController: An Anchor cannot occur before "
					+ "the first authored Segment."
				)
			)
			return false

		if anchor_time > hit_time and not is_equal_approx(
			anchor_time,
			hit_time
		):
			push_error(
				"NoteMotionController: An Anchor cannot occur after Hit Time."
			)
			return false

		if (
			is_equal_approx(anchor_time, hit_time)
			and not is_zero_approx(
				float(anchor["base_speed_seconds"])
			)
		):
			push_error(
				(
					"NoteMotionController: A base_speed_seconds Anchor "
					+ "at Hit Time must use 0.0."
				)
			)
			return false

		previous_anchor_time = anchor_time

	var previous_teleport_time: float = -INF

	for teleport_index: int in range(teleports.size()):
		var teleport_value: Variant = teleports[teleport_index]

		if not (teleport_value is Dictionary):
			push_error(
				"NoteMotionController: Teleport %d must be a Dictionary."
				% teleport_index
			)
			return false

		var teleport: Dictionary = teleport_value

		if teleport.has("progress"):
			push_error(
				(
					"NoteMotionController: Teleport %d cannot contain "
					+ "authored 'progress'."
				)
				% teleport_index
			)
			return false

		var required_teleport_keys: Array[String] = [
			"time",
			"delta_base_speed_seconds"
		]

		for key: String in required_teleport_keys:
			if not teleport.has(key):
				push_error(
					"NoteMotionController: Teleport %d is missing '%s'."
					% [teleport_index, key]
				)
				return false

			if not is_numeric_value(teleport[key]):
				push_error(
					(
						"NoteMotionController: Teleport %d key '%s' "
						+ "must be finite and numeric."
					)
					% [teleport_index, key]
				)
				return false

		var teleport_time: float = float(teleport["time"])
		var delta_base_speed_seconds: float = float(
			teleport["delta_base_speed_seconds"]
		)

		if teleport_time <= previous_teleport_time:
			push_error(
				"NoteMotionController: Teleport times must be strictly increasing."
			)
			return false

		if is_zero_approx(delta_base_speed_seconds):
			push_error(
				(
					"NoteMotionController: Teleport %d needs a non-zero "
					+ "delta_base_speed_seconds."
				)
				% teleport_index
			)
			return false

		if teleport_time < authored_start_time and not is_equal_approx(
			teleport_time,
			authored_start_time
		):
			push_error(
				(
					"NoteMotionController: A Teleport cannot occur before "
					+ "the first authored Segment."
				)
			)
			return false

		if teleport_time > hit_time and not is_equal_approx(
			teleport_time,
			hit_time
		):
			push_error(
				"NoteMotionController: A Teleport cannot occur after Hit Time."
			)
			return false

		if not is_authored_segment_boundary(
			segments,
			teleport_time,
			hit_time
		):
			push_error(
				(
					"NoteMotionController: Teleport %d must occur at "
					+ "an authored Segment boundary."
				)
				% teleport_index
			)
			return false

		previous_teleport_time = teleport_time

	return true

func is_authored_segment_boundary(
	segments: Array,
	time: float,
	hit_time: float
) -> bool:
	if is_equal_approx(time, hit_time):
		return true

	for segment_value: Variant in segments:
		var segment: Dictionary = segment_value

		if is_equal_approx(
			float(segment["start_time"]),
			time
		):
			return true

	return false

# ================================================================
# Runtime Motion Plan Validation
# ================================================================

func validate_motion_plan(
	motion_plan: Dictionary,
	base_note_speed: float
) -> bool:
	if motion_plan.is_empty():
		push_error(
			"NoteMotionController: Motion Plan cannot be empty."
		)
		return false

	if not validate_motion_plan_keys(motion_plan):
		return false

	if not is_numeric_value(motion_plan["spawn_time"]):
		push_error(
			"NoteMotionController: Spawn Time must be finite and numeric."
		)
		return false

	if not is_numeric_value(motion_plan["hit_time"]):
		push_error(
			"NoteMotionController: Hit Time must be finite and numeric."
		)
		return false

	if not is_numeric_value(motion_plan["travel_displacement"]):
		push_error(
			(
				"NoteMotionController: Travel Displacement "
				+ "must be finite and numeric."
			)
		)
		return false

	var spawn_time: float = float(motion_plan["spawn_time"])
	var hit_time: float = float(motion_plan["hit_time"])
	var travel_displacement: float = float(
		motion_plan["travel_displacement"]
	)
	var segments_value: Variant = motion_plan["segments"]
	var teleports_value: Variant = motion_plan["teleports"]

	if hit_time <= spawn_time:
		push_error(
			"NoteMotionController: Hit Time must be later than Spawn Time."
		)
		return false

	if travel_displacement <= 0.0:
		push_error(
			"NoteMotionController: Travel Displacement must be positive."
		)
		return false

	if not (segments_value is Array):
		push_error(
			"NoteMotionController: Segments must be an Array."
		)
		return false

	if not (teleports_value is Array):
		push_error(
			"NoteMotionController: Teleports must be an Array."
		)
		return false

	var segments: Array = segments_value
	var teleports: Array = teleports_value

	if segments.is_empty():
		push_error(
			"NoteMotionController: Motion Plan must contain a Segment."
		)
		return false

	for segment_index: int in range(segments.size()):
		var segment_value: Variant = segments[segment_index]

		if not (segment_value is Dictionary):
			push_error(
				"NoteMotionController: Segment %d must be a Dictionary."
				% segment_index
			)
			return false

		if not validate_runtime_segment(
			segment_value,
			segment_index
		):
			return false

	if not validate_segment_time_continuity(
		segments,
		spawn_time,
		hit_time
	):
		return false

	if not validate_runtime_teleports(
		teleports,
		segments,
		spawn_time,
		hit_time,
		base_note_speed
	):
		return false

	if not validate_segment_displacement_continuity(
		segments,
		travel_displacement,
		teleports,
		spawn_time,
		hit_time
	):
		return false

	return true

func validate_motion_plan_for_note(
	motion_plan: Dictionary,
	expected_hit_time: float,
	expected_travel_displacement: float,
	base_note_speed: float
) -> bool:
	if not validate_motion_plan(
		motion_plan,
		base_note_speed
	):
		return false

	if not is_equal_approx(
		float(motion_plan["hit_time"]),
		expected_hit_time
	):
		push_error(
			"NoteMotionController: Motion Plan Hit Time does not match Note."
		)
		return false

	if not is_equal_approx(
		float(motion_plan["travel_displacement"]),
		expected_travel_displacement
	):
		push_error(
			(
				"NoteMotionController: Motion Plan Travel Displacement "
				+ "does not match the lane."
			)
		)
		return false

	return true

func validate_motion_plan_keys(
	motion_plan: Dictionary
) -> bool:
	var required_keys: Array[String] = [
		"spawn_time",
		"hit_time",
		"travel_displacement",
		"segments",
		"teleports"
	]

	for key: String in required_keys:
		if motion_plan.has(key):
			continue

		push_error(
			"NoteMotionController: Motion Plan is missing key '%s'."
			% key
		)
		return false

	return true

func validate_runtime_segment(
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
		if not segment.has(key):
			push_error(
				"NoteMotionController: Segment %d is missing '%s'."
				% [segment_index, key]
			)
			return false

		if not is_numeric_value(segment[key]):
			push_error(
				(
					"NoteMotionController: Segment %d key '%s' "
					+ "must be finite and numeric."
				)
				% [segment_index, key]
			)
			return false

	if float(segment["end_time"]) <= float(segment["start_time"]):
		push_error(
			"NoteMotionController: Segment %d needs positive duration."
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

	if not is_equal_approx(
		float(first_segment["start_time"]),
		spawn_time
	):
		push_error(
			"NoteMotionController: First Segment must begin at Spawn Time."
		)
		return false

	for segment_index: int in range(segments.size() - 1):
		var current_segment: Dictionary = segments[segment_index]
		var next_segment: Dictionary = segments[segment_index + 1]

		if not is_equal_approx(
			float(current_segment["end_time"]),
			float(next_segment["start_time"])
		):
			push_error(
				"NoteMotionController: Runtime Segment times must be continuous."
			)
			return false

	var last_segment: Dictionary = segments[segments.size() - 1]

	if not is_equal_approx(
		float(last_segment["end_time"]),
		hit_time
	):
		push_error(
			"NoteMotionController: Final Segment must end at Hit Time."
		)
		return false

	return true

func validate_runtime_teleports(
	runtime_teleports: Array,
	segments: Array,
	spawn_time: float,
	hit_time: float,
	base_note_speed: float
) -> bool:
	var previous_time: float = -INF

	for teleport_index: int in range(runtime_teleports.size()):
		var teleport_value: Variant = runtime_teleports[teleport_index]

		if not (teleport_value is Dictionary):
			push_error(
				"NoteMotionController: Runtime Teleport %d must be a Dictionary."
				% teleport_index
			)
			return false

		var teleport: Dictionary = teleport_value
		var required_keys: Array[String] = [
			"time",
			"delta_base_speed_seconds",
			"resolved_displacement_delta",
			"resolved_before_displacement",
			"resolved_after_displacement"
		]

		for key: String in required_keys:
			if not teleport.has(key):
				push_error(
					"NoteMotionController: Runtime Teleport %d is missing '%s'."
					% [teleport_index, key]
				)
				return false

			if not is_numeric_value(teleport[key]):
				push_error(
					(
						"NoteMotionController: Runtime Teleport %d key '%s' "
						+ "must be finite and numeric."
					)
					% [teleport_index, key]
				)
				return false

		var teleport_time: float = float(teleport["time"])
		var delta_base_speed_seconds: float = float(
			teleport["delta_base_speed_seconds"]
		)
		var resolved_delta: float = float(
			teleport["resolved_displacement_delta"]
		)
		var resolved_before: float = float(
			teleport["resolved_before_displacement"]
		)
		var resolved_after: float = float(
			teleport["resolved_after_displacement"]
		)

		if teleport_time <= previous_time:
			push_error(
				"NoteMotionController: Runtime Teleport times must increase."
			)
			return false

		if teleport_time < spawn_time and not is_equal_approx(
			teleport_time,
			spawn_time
		):
			push_error(
				"NoteMotionController: Runtime Teleport occurs before Spawn Time."
			)
			return false

		if teleport_time > hit_time and not is_equal_approx(
			teleport_time,
			hit_time
		):
			push_error(
				"NoteMotionController: Runtime Teleport occurs after Hit Time."
			)
			return false

		if is_zero_approx(delta_base_speed_seconds):
			push_error(
				"NoteMotionController: Runtime Teleport delta cannot be zero."
			)
			return false

		if absf(
			resolved_delta
			- base_note_speed * delta_base_speed_seconds
		) > POSITION_EPSILON:
			push_error(
				"NoteMotionController: Runtime Teleport delta was resolved incorrectly."
			)
			return false

		if absf(
			(resolved_after - resolved_before)
			- resolved_delta
		) > POSITION_EPSILON:
			push_error(
				"NoteMotionController: Runtime Teleport positions do not match its delta."
			)
			return false

		if not is_runtime_segment_boundary(
			segments,
			teleport_time,
			hit_time
		):
			push_error(
				"NoteMotionController: Runtime Teleport is not on a Segment boundary."
			)
			return false

		previous_time = teleport_time

	return true

func is_runtime_segment_boundary(
	segments: Array,
	time: float,
	hit_time: float
) -> bool:
	if is_equal_approx(time, hit_time):
		return true

	for segment_value: Variant in segments:
		var segment: Dictionary = segment_value

		if is_equal_approx(
			float(segment["start_time"]),
			time
		):
			return true

	return false

func validate_segment_displacement_continuity(
	segments: Array,
	travel_displacement: float,
	runtime_teleports: Array,
	spawn_time: float,
	hit_time: float
) -> bool:
	var first_segment: Dictionary = segments[0]
	var first_start_displacement: float = float(
		first_segment["start_displacement"]
	)

	if absf(first_start_displacement) > POSITION_EPSILON:
		var spawn_teleport: Dictionary = get_teleport_at_time(
			runtime_teleports,
			spawn_time
		)

		if spawn_teleport.is_empty():
			push_error(
				(
					"NoteMotionController: A non-zero first Segment "
					+ "displacement requires a Teleport at Spawn Time."
				)
			)
			return false

		var spawn_delta: float = float(
			spawn_teleport["resolved_displacement_delta"]
		)
		var pre_spawn_displacement: float = (
			first_start_displacement - spawn_delta
		)

		if pre_spawn_displacement > POSITION_EPSILON:
			push_error(
				(
					"NoteMotionController: Teleport Spawn begins after "
					+ "the note was already visible."
				)
			)
			return false

		if (
			pre_spawn_displacement < -POSITION_EPSILON
			and first_start_displacement < -POSITION_EPSILON
		):
			push_error(
				(
					"NoteMotionController: Teleport Spawn must either "
					+ "enter the visible tunnel or begin at the Spawn Point."
				)
			)
			return false

	for segment_index: int in range(segments.size() - 1):
		var current_segment: Dictionary = segments[segment_index]
		var next_segment: Dictionary = segments[segment_index + 1]
		var boundary_time: float = float(
			current_segment["end_time"]
		)
		var current_end_displacement: float = (
			float(current_segment["start_displacement"])
			+ float(current_segment["velocity"])
			* (
				float(current_segment["end_time"])
				- float(current_segment["start_time"])
			)
		)
		var expected_next_start_displacement: float = (
			current_end_displacement
			+ get_teleport_displacement_delta_at_time(
				runtime_teleports,
				boundary_time
			)
		)
		var next_start_displacement: float = float(
			next_segment["start_displacement"]
		)

		if absf(
			expected_next_start_displacement
			- next_start_displacement
		) > POSITION_EPSILON:
			push_error(
				(
					"NoteMotionController: Runtime Segment %d does not "
					+ "connect to Segment %d through the declared "
					+ "Teleport delta."
				)
				% [segment_index, segment_index + 1]
			)
			return false

	var last_segment: Dictionary = segments[segments.size() - 1]
	var final_displacement_before_teleport: float = (
		float(last_segment["start_displacement"])
		+ float(last_segment["velocity"])
		* (
			float(last_segment["end_time"])
			- float(last_segment["start_time"])
		)
	)
	var final_displacement_after_teleport: float = (
		final_displacement_before_teleport
		+ get_teleport_displacement_delta_at_time(
			runtime_teleports,
			hit_time
		)
	)

	if absf(
		final_displacement_after_teleport - travel_displacement
	) > POSITION_EPSILON:
		push_error(
			(
				"NoteMotionController: Runtime Motion Plan must reach "
				+ "the Judgment Point at Hit Time, including any "
				+ "Hit Time Teleport."
			)
		)
		return false

	return true

# ================================================================
# Shared Validation Helpers
# ================================================================

func get_teleport_at_time(
	runtime_teleports: Array,
	time: float
) -> Dictionary:
	for teleport_value: Variant in runtime_teleports:
		var teleport: Dictionary = teleport_value

		if is_equal_approx(float(teleport["time"]), time):
			return teleport

	return {}

func get_teleport_displacement_delta_at_time(
	runtime_teleports: Array,
	time: float
) -> float:
	var teleport: Dictionary = get_teleport_at_time(
		runtime_teleports,
		time
	)

	if teleport.is_empty():
		return 0.0

	return float(teleport["resolved_displacement_delta"])

func is_numeric_value(
	value: Variant
) -> bool:
	if not (
		value is int
		or value is float
	):
		return false

	return is_finite(float(value))
