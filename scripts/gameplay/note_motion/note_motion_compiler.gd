class_name NoteMotionCompiler
extends RefCounted


const POSITION_EPSILON: float = 0.001


var validator: NoteMotionValidator

func _init(validator_value: NoteMotionValidator) -> void:
	validator = validator_value


# ================================================================
# Authored Motion Plan Compilation
# ================================================================

# Authored chart data contains:
# - segments: fixed time ranges + speed_scale values.
# - optional anchors, each containing time + base_speed_seconds.
# - optional teleports, each containing time +
#   delta_base_speed_seconds.
#
# Progress is never authored. It is resolved only after Base Note Speed
# and lane travel displacement are known.

func compile(
	authored_motion_plan: Dictionary,
	hit_time: float,
	travel_displacement: float,
	base_note_speed: float,
	time_offset: float = 0.0,
	preserve_mathematical_path: bool = false
) -> Dictionary:
	var shifted_plan: Dictionary = shift_authored_plan_times(
		authored_motion_plan,
		time_offset
	)

	if shifted_plan.is_empty():
		return {}

	if not validator.validate_authored_motion_plan(
		shifted_plan,
		hit_time
	):
		return {}

	var runtime_teleports: Array = build_runtime_teleports(
		shifted_plan["teleports"],
		base_note_speed
	)

	var authored_segments: Array = shifted_plan["segments"]
	var full_runtime_segments: Array = (
		compile_segments_backward_from_hit(
			authored_segments,
			travel_displacement,
			runtime_teleports,
			base_note_speed
		)
	)

	if full_runtime_segments.is_empty():
		return {}

	if not resolve_runtime_teleport_positions(
		runtime_teleports,
		full_runtime_segments,
		hit_time,
		travel_displacement
	):
		return {}

	var runtime_anchors: Array = build_runtime_anchors(
		shifted_plan["anchors"],
		hit_time,
		travel_displacement,
		base_note_speed
	)

	if runtime_anchors.is_empty():
		return {}

	# Validate Anchor meaning against the complete mathematical path before
	# trimming any offscreen movement before the note enters the Spawn Point.
	# At a Teleport boundary, the Anchor observes the post-Teleport position.
	if not validate_compiled_anchors(
		runtime_anchors,
		full_runtime_segments,
		hit_time,
		travel_displacement
	):
		return {}

	var visible_result: Dictionary = build_visible_runtime_segments(
		full_runtime_segments,
		runtime_teleports,
		hit_time,
		travel_displacement,
		base_note_speed
	)

	if visible_result.is_empty():
		return {}

	var runtime_motion_plan: Dictionary = {
		"spawn_time": float(visible_result["spawn_time"]),
		"hit_time": hit_time,
		"travel_displacement": travel_displacement,
		"segments": visible_result["segments"],
		"teleports": visible_result["teleports"],
		"anchors": runtime_anchors
	}

	# Tap Notes only need the visible runtime path. A Hold endpoint may need
	# to be evaluated earlier than its own ordinary spawn_time because Head
	# and Tail share Head's spawn time. Preserve the untrimmed path only for
	# that opt-in Hold compilation mode so Tap behavior stays unchanged.
	if preserve_mathematical_path:
		runtime_motion_plan["mathematical_segments"] = (
			full_runtime_segments.duplicate(true)
		)
		runtime_motion_plan["mathematical_teleports"] = (
			runtime_teleports.duplicate(true)
		)

	if not validator.validate_motion_plan(
		runtime_motion_plan,
		base_note_speed
	):
		push_error(
			(
				"NoteMotionCompiler: Failed to compile "
				+ "a valid runtime Motion Plan."
			)
		)
		return {}

	return runtime_motion_plan

func shift_authored_plan_times(
	authored_motion_plan: Dictionary,
	time_offset: float
) -> Dictionary:
	if authored_motion_plan.is_empty():
		push_error(
			"NoteMotionController: Authored Motion Plan cannot be empty."
		)
		return {}

	if not is_finite(time_offset):
		push_error(
			"NoteMotionController: Time Offset must be finite."
		)
		return {}

	if not authored_motion_plan.has("segments"):
		push_error(
			"NoteMotionController: Authored Motion Plan is missing 'segments'."
		)
		return {}

	var segments_value: Variant = authored_motion_plan["segments"]

	if not (segments_value is Array):
		push_error(
			"NoteMotionController: Authored segments must be an Array."
		)
		return {}

	var shifted_plan: Dictionary = authored_motion_plan.duplicate(true)

	if not shifted_plan.has("anchors"):
		shifted_plan["anchors"] = []

	if not shifted_plan.has("teleports"):
		shifted_plan["teleports"] = []

	var anchors_value: Variant = shifted_plan["anchors"]
	var teleports_value: Variant = shifted_plan["teleports"]

	if not (anchors_value is Array):
		push_error(
			"NoteMotionController: Authored anchors must be an Array."
		)
		return {}

	if not (teleports_value is Array):
		push_error(
			"NoteMotionController: Authored teleports must be an Array."
		)
		return {}

	var shifted_anchors: Array = shifted_plan["anchors"]
	var shifted_teleports: Array = shifted_plan["teleports"]
	var shifted_segments: Array = shifted_plan["segments"]

	for anchor_index: int in range(shifted_anchors.size()):
		var anchor_value: Variant = shifted_anchors[anchor_index]

		if not (anchor_value is Dictionary):
			push_error(
				"NoteMotionController: Anchor %d must be a Dictionary."
				% anchor_index
			)
			return {}

		var anchor: Dictionary = anchor_value

		if not anchor.has("time") or not validator.is_numeric_value(anchor["time"]):
			push_error(
				"NoteMotionController: Anchor %d needs a finite numeric time."
				% anchor_index
			)
			return {}

		anchor["time"] = float(anchor["time"]) + time_offset

	for teleport_index: int in range(shifted_teleports.size()):
		var teleport_value: Variant = shifted_teleports[teleport_index]

		if not (teleport_value is Dictionary):
			push_error(
				"NoteMotionController: Teleport %d must be a Dictionary."
				% teleport_index
			)
			return {}

		var teleport: Dictionary = teleport_value

		if (
			not teleport.has("time")
			or not validator.is_numeric_value(teleport["time"])
		):
			push_error(
				"NoteMotionController: Teleport %d needs a finite numeric time."
				% teleport_index
			)
			return {}

		teleport["time"] = float(teleport["time"]) + time_offset

	for segment_index: int in range(shifted_segments.size()):
		var segment_value: Variant = shifted_segments[segment_index]

		if not (segment_value is Dictionary):
			push_error(
				"NoteMotionController: Authored Segment %d must be a Dictionary."
				% segment_index
			)
			return {}

		var segment: Dictionary = segment_value

		if (
			not segment.has("start_time")
			or not validator.is_numeric_value(segment["start_time"])
		):
			push_error(
				(
					"NoteMotionController: Authored Segment %d "
					+ "needs a finite numeric start_time."
				)
				% segment_index
			)
			return {}

		if (
			not segment.has("end_time")
			or not validator.is_numeric_value(segment["end_time"])
		):
			push_error(
				(
					"NoteMotionController: Authored Segment %d "
					+ "needs a finite numeric end_time."
				)
				% segment_index
			)
			return {}

		segment["start_time"] = (
			float(segment["start_time"]) + time_offset
		)
		segment["end_time"] = (
			float(segment["end_time"]) + time_offset
		)

	return shifted_plan

func build_runtime_teleports(
	authored_teleports: Array,
	base_note_speed: float
) -> Array:
	var runtime_teleports: Array = []

	for teleport_value: Variant in authored_teleports:
		var authored_teleport: Dictionary = teleport_value
		var delta_base_speed_seconds: float = float(
			authored_teleport["delta_base_speed_seconds"]
		)

		runtime_teleports.append(
			{
				"time": float(authored_teleport["time"]),
				"delta_base_speed_seconds": delta_base_speed_seconds,
				"resolved_displacement_delta": (
					base_note_speed * delta_base_speed_seconds
				)
			}
		)

	return runtime_teleports

func get_teleport_at_time(
	runtime_teleports: Array,
	time: float
) -> Dictionary:
	for teleport_value: Variant in runtime_teleports:
		var teleport: Dictionary = teleport_value

		if is_equal_approx(float(teleport["time"]), time):
			return teleport

	return {}

func has_teleport_at_time(
	runtime_teleports: Array,
	time: float
) -> bool:
	var teleport: Dictionary = get_teleport_at_time(
		runtime_teleports,
		time
	)

	return not teleport.is_empty()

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

func resolve_runtime_teleport_positions(
	runtime_teleports: Array,
	full_runtime_segments: Array,
	hit_time: float,
	travel_displacement: float
) -> bool:
	for teleport_index: int in range(runtime_teleports.size()):
		var teleport: Dictionary = runtime_teleports[teleport_index]
		var teleport_time: float = float(teleport["time"])
		var delta_displacement: float = float(
			teleport["resolved_displacement_delta"]
		)
		var after_displacement: float = INF

		if is_equal_approx(teleport_time, hit_time):
			after_displacement = travel_displacement
		else:
			for segment_value: Variant in full_runtime_segments:
				var segment: Dictionary = segment_value

				if is_equal_approx(
					float(segment["start_time"]),
					teleport_time
				):
					after_displacement = float(
						segment["start_displacement"]
					)
					break

		if after_displacement == INF:
			push_error(
				(
					"NoteMotionController: Could not resolve the "
					+ "post-Teleport position for Teleport %d."
				)
				% teleport_index
			)
			return false

		teleport["resolved_after_displacement"] = after_displacement
		teleport["resolved_before_displacement"] = (
			after_displacement - delta_displacement
		)

	return true

func filter_runtime_teleports_from_time(
	runtime_teleports: Array,
	start_time: float
) -> Array:
	var filtered_teleports: Array = []

	for teleport_value: Variant in runtime_teleports:
		var teleport: Dictionary = teleport_value
		var teleport_time: float = float(teleport["time"])

		if (
			teleport_time > start_time
			or is_equal_approx(teleport_time, start_time)
		):
			filtered_teleports.append(teleport.duplicate(true))

	return filtered_teleports

func compile_segments_backward_from_hit(
	authored_segments: Array,
	travel_displacement: float,
	runtime_teleports: Array,
	base_note_speed: float
) -> Array:
	var runtime_segments: Array = []
	var next_boundary_after_teleport: float = travel_displacement

	for segment_index: int in range(
		authored_segments.size() - 1,
		-1,
		-1
	):
		var authored_segment: Dictionary = authored_segments[segment_index]
		var start_time: float = float(authored_segment["start_time"])
		var end_time: float = float(authored_segment["end_time"])
		var speed_scale: float = float(authored_segment["speed_scale"])
		var velocity: float = base_note_speed * speed_scale
		var duration: float = end_time - start_time
		var exit_teleport_displacement: float = (
			get_teleport_displacement_delta_at_time(
				runtime_teleports,
				end_time
			)
		)
		var end_displacement_before_teleport: float = (
			next_boundary_after_teleport
			- exit_teleport_displacement
		)
		var start_displacement_after_entry_teleport: float = (
			end_displacement_before_teleport
			- velocity * duration
		)

		var runtime_segment: Dictionary = {
			"start_time": start_time,
			"end_time": end_time,
			"start_displacement": start_displacement_after_entry_teleport,
			"velocity": velocity,
			"speed_scale": speed_scale
		}

		runtime_segments.push_front(runtime_segment)
		next_boundary_after_teleport = (
			start_displacement_after_entry_teleport
		)

	return runtime_segments

func build_runtime_anchors(
	authored_anchors: Array,
	hit_time: float,
	travel_displacement: float,
	base_note_speed: float
) -> Array:
	var runtime_anchors: Array = authored_anchors.duplicate(true)
	var has_hit_anchor: bool = false

	for anchor_value: Variant in runtime_anchors:
		var anchor: Dictionary = anchor_value

		if is_equal_approx(float(anchor["time"]), hit_time):
			has_hit_anchor = true
			break

	if not has_hit_anchor:
		runtime_anchors.append(
			{
				"time": hit_time,
				"base_speed_seconds": 0.0
			}
		)

	for anchor_index: int in range(runtime_anchors.size()):
		var anchor: Dictionary = runtime_anchors[anchor_index]
		var resolved_displacement: float = resolve_anchor_displacement(
			anchor,
			travel_displacement,
			base_note_speed
		)

		if not is_finite(resolved_displacement):
			push_error(
				"NoteMotionController: Could not resolve Anchor %d."
				% anchor_index
			)
			return []

		anchor["resolved_displacement"] = resolved_displacement
		anchor["resolved_progress"] = (
			resolved_displacement / travel_displacement
		)

	return runtime_anchors

func resolve_anchor_displacement(
	anchor: Dictionary,
	travel_displacement: float,
	base_note_speed: float
) -> float:
	if not anchor.has("base_speed_seconds"):
		return INF

	return (
		travel_displacement
		+ base_note_speed
		* float(anchor["base_speed_seconds"])
	)

func validate_compiled_anchors(
	runtime_anchors: Array,
	full_runtime_segments: Array,
	hit_time: float,
	travel_displacement: float
) -> bool:
	for anchor_index: int in range(runtime_anchors.size()):
		var anchor: Dictionary = runtime_anchors[anchor_index]
		var anchor_time: float = float(anchor["time"])
		var expected_displacement: float = float(
			anchor["resolved_displacement"]
		)
		var actual_displacement: float = INF

		if is_equal_approx(anchor_time, hit_time):
			# Hit Time is the post-Teleport Judgment Point state.
			actual_displacement = travel_displacement
		else:
			actual_displacement = get_displacement_from_segments(
				full_runtime_segments,
				anchor_time
			)

		if actual_displacement == INF:
			push_error(
				(
					"NoteMotionController: Anchor %d is not covered "
					+ "by the authored Segments."
				)
				% anchor_index
			)
			return false

		if absf(
			actual_displacement - expected_displacement
		) > POSITION_EPSILON:
			var anchor_description: String = (
				"base_speed_seconds %.6f"
				% float(anchor["base_speed_seconds"])
			)

			push_error(
				(
					"NoteMotionController: Anchor %d (%s) requires "
					+ "displacement %.6f, but the compiled movement reaches "
					+ "%.6f. At a Teleport boundary, Anchors use the "
					+ "post-Teleport position."
				)
				% [
					anchor_index,
					anchor_description,
					expected_displacement,
					actual_displacement
				]
			)
			return false

	return true


# The authored mathematical path may begin behind the visible Spawn Point.
# Runtime spawning begins at the first continuous crossing of displacement 0,
# or at a Teleport that jumps from the offscreen side into the visible tunnel.
# If the path is already visible before the first authored Segment, a normal
# +1.0 Base Speed Segment is prepended and spawn_time is solved backward.

func build_visible_runtime_segments(
	full_runtime_segments: Array,
	full_runtime_teleports: Array,
	hit_time: float,
	travel_displacement: float,
	base_note_speed: float
) -> Dictionary:
	if full_runtime_segments.is_empty():
		push_error(
			"NoteMotionController: Cannot build an empty runtime path."
		)
		return {}

	var first_segment: Dictionary = full_runtime_segments[0]
	var first_start_time: float = float(first_segment["start_time"])
	var first_post_teleport_displacement: float = float(
		first_segment["start_displacement"]
	)
	var first_teleport_delta: float = (
		get_teleport_displacement_delta_at_time(
			full_runtime_teleports,
			first_start_time
		)
	)
	var first_pre_teleport_displacement: float = (
		first_post_teleport_displacement
		- first_teleport_delta
	)
	var visible_segments: Array = full_runtime_segments.duplicate(true)
	var spawn_time: float = first_start_time
	var spawn_via_teleport: bool = false

	if first_pre_teleport_displacement > POSITION_EPSILON:
		var pre_segment_duration: float = (
			first_pre_teleport_displacement / base_note_speed
		)
		spawn_time = first_start_time - pre_segment_duration

		visible_segments.push_front(
			{
				"start_time": spawn_time,
				"end_time": first_start_time,
				"start_displacement": 0.0,
				"velocity": base_note_speed,
				"speed_scale": 1.0
			}
		)
	elif absf(first_pre_teleport_displacement) <= POSITION_EPSILON:
		spawn_time = first_start_time
		spawn_via_teleport = not is_zero_approx(
			first_teleport_delta
		)

		if not spawn_via_teleport:
			var normalized_first_segment: Dictionary = (
				visible_segments[0]
			)
			normalized_first_segment["start_displacement"] = 0.0
			visible_segments[0] = normalized_first_segment
	else:
		var visible_entry: Dictionary = find_first_visible_entry(
			full_runtime_segments,
			full_runtime_teleports,
			hit_time,
			travel_displacement
		)

		if visible_entry.is_empty():
			push_error(
				(
					"NoteMotionController: The authored path never enters "
					+ "the visible tunnel before Hit Time."
				)
			)
			return {}

		spawn_time = float(visible_entry["time"])
		spawn_via_teleport = bool(
			visible_entry["via_teleport"]
		)

		if spawn_time >= hit_time or is_equal_approx(
			spawn_time,
			hit_time
		):
			push_error(
				(
					"NoteMotionController: A note cannot first become visible "
					+ "exactly at Hit Time."
				)
			)
			return {}

		visible_segments = trim_segments_from_entry(
			full_runtime_segments,
			spawn_time,
			spawn_via_teleport
		)

		if visible_segments.is_empty():
			push_error(
				"NoteMotionController: Could not trim the runtime path."
			)
			return {}

	var visible_teleports: Array = filter_runtime_teleports_from_time(
		full_runtime_teleports,
		spawn_time
	)

	return {
		"spawn_time": spawn_time,
		"segments": visible_segments,
		"teleports": visible_teleports,
		"spawn_via_teleport": spawn_via_teleport
	}

func find_first_visible_entry(
	segments: Array,
	runtime_teleports: Array,
	hit_time: float,
	travel_displacement: float
) -> Dictionary:
	if segments.is_empty():
		return {}

	var first_segment: Dictionary = segments[0]
	var first_time: float = float(first_segment["start_time"])
	var first_post_displacement: float = float(
		first_segment["start_displacement"]
	)
	var first_delta: float = get_teleport_displacement_delta_at_time(
		runtime_teleports,
		first_time
	)
	var first_pre_displacement: float = (
		first_post_displacement - first_delta
	)

	if (
		first_pre_displacement < -POSITION_EPSILON
		and first_post_displacement >= -POSITION_EPSILON
		and not is_zero_approx(first_delta)
	):
		return {
			"time": first_time,
			"via_teleport": true
		}

	for segment_index: int in range(segments.size()):
		var segment: Dictionary = segments[segment_index]
		var start_time: float = float(segment["start_time"])
		var end_time: float = float(segment["end_time"])
		var start_displacement: float = float(
			segment["start_displacement"]
		)
		var velocity: float = float(segment["velocity"])
		var end_displacement_before_teleport: float = (
			start_displacement
			+ velocity * (end_time - start_time)
		)

		if start_displacement >= -POSITION_EPSILON:
			return {
				"time": start_time,
				"via_teleport": has_teleport_at_time(
					runtime_teleports,
					start_time
				)
			}

		if (
			velocity > 0.0
			and start_displacement < 0.0
			and end_displacement_before_teleport >= -POSITION_EPSILON
		):
			var crossing_time: float = (
				start_time
				+ (-start_displacement / velocity)
			)

			if crossing_time < end_time and not is_equal_approx(
				crossing_time,
				end_time
			):
				return {
					"time": crossing_time,
					"via_teleport": false
				}

			var boundary_post_displacement: float = INF

			if segment_index < segments.size() - 1:
				var next_segment: Dictionary = segments[
					segment_index + 1
				]
				boundary_post_displacement = float(
					next_segment["start_displacement"]
				)
			elif is_equal_approx(end_time, hit_time):
				# The Hit Time state is always the Judgment Point.
				boundary_post_displacement = travel_displacement

			if boundary_post_displacement >= -POSITION_EPSILON:
				return {
					"time": end_time,
					"via_teleport": has_teleport_at_time(
						runtime_teleports,
						end_time
					)
				}

		if segment_index >= segments.size() - 1:
			continue

		var next_segment: Dictionary = segments[segment_index + 1]
		var next_start_displacement: float = float(
			next_segment["start_displacement"]
		)

		if (
			end_displacement_before_teleport < -POSITION_EPSILON
			and next_start_displacement >= -POSITION_EPSILON
			and has_teleport_at_time(
				runtime_teleports,
				end_time
			)
		):
			return {
				"time": end_time,
				"via_teleport": true
			}

	return {}

func trim_segments_from_entry(
	segments: Array,
	entry_time: float,
	preserve_boundary_start: bool
) -> Array:
	var trimmed_segments: Array = []

	for segment_value: Variant in segments:
		var segment: Dictionary = segment_value
		var start_time: float = float(segment["start_time"])
		var end_time: float = float(segment["end_time"])

		if end_time < entry_time or is_equal_approx(
			end_time,
			entry_time
		):
			continue

		var trimmed_segment: Dictionary = segment.duplicate(true)

		if entry_time > start_time and not is_equal_approx(
			entry_time,
			start_time
		):
			trimmed_segment["start_time"] = entry_time
			trimmed_segment["start_displacement"] = 0.0
		elif trimmed_segments.is_empty() and not preserve_boundary_start:
			trimmed_segment["start_displacement"] = 0.0

		trimmed_segments.append(trimmed_segment)

	return trimmed_segments

func get_displacement_from_segments(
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


# ================================================================
# Runtime Motion Evaluation
# ================================================================

# Runtime Motion Plans are validated before gameplay. These functions
# intentionally avoid full validation on every frame.
