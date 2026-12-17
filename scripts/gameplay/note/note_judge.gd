class_name NoteJudge
extends Node


signal judged(result: Dictionary)


const PERFECT_WINDOW: float = 0.03
# Not used for scoring. Used as an ultimate timing-accuracy evaluation.

const ACCURATE_WINDOW: float = 0.07
const EXCELLENT_WINDOW: float = 0.12

const BAD_WINDOW: float = 0.15
# A note becomes Miss after passing the late BAD_WINDOW.
# Pressing within this outer window gives a Bad judgment.


# Intentionally judges the earliest still-judgeable non-Bad note on the lane.
# If none exists, it judges the earliest Bad candidate. One press judges at
# most one Tap or Hold Head.

@export_category("References")
@export var gameplay_clock: GameplayClock
@export var notes_root: Node3D


var lane_pressed_states: Array[bool] = []


func _ready() -> void:
	_ensure_lane_states()
	validate_references()


func validate_references() -> bool:
	if gameplay_clock == null:
		push_error("NoteJudge: Gameplay Clock has not been assigned.")
		return false

	if notes_root == null:
		push_error("NoteJudge: Notes Root has not been assigned.")
		return false

	return true


func get_current_gameplay_time() -> float:
	if gameplay_clock == null:
		push_error("NoteJudge: Gameplay Clock has not been assigned.")
		return 0.0

	return gameplay_clock.get_gameplay_time()


func handle_lane_pressed(lane: int) -> void:
	if not _is_valid_lane(lane):
		return

	_ensure_lane_states()
	lane_pressed_states[lane] = true

	if not validate_references() or not gameplay_clock.can_process_gameplay():
		return

	var current_time: float = get_current_gameplay_time()
	_notify_hold_notes_of_press(lane, current_time)
	try_hit(lane)


func handle_lane_released(lane: int) -> void:
	if not _is_valid_lane(lane):
		return

	_ensure_lane_states()
	lane_pressed_states[lane] = false

	if not validate_references() or not gameplay_clock.can_process_gameplay():
		return

	_notify_hold_notes_of_release(
		lane,
		get_current_gameplay_time()
	)


func is_lane_pressed(lane: int) -> bool:
	if not _is_valid_lane(lane):
		return false

	_ensure_lane_states()
	return lane_pressed_states[lane]


func try_hit(lane: int) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if not _is_valid_lane(lane):
		return

	var current_time: float = get_current_gameplay_time()
	var note_to_judge: Node = find_note_to_judge(lane, current_time)

	if note_to_judge == null:
		print("No judgeable note on lane ", lane)
		return

	var candidate_hit_time: float = _get_candidate_hit_time(note_to_judge)
	var timing_error: float = current_time - candidate_hit_time
	var judgment_name: String = get_judgment_name(timing_error)
	var timing_direction: String = get_timing_direction(timing_error)

	print(
		timing_direction,
		" ",
		judgment_name,
		" on lane ",
		lane,
		". Gameplay time: ",
		current_time,
		". Hit time: ",
		candidate_hit_time,
		". Timing error: ",
		timing_error,
		" seconds"
	)

	var tap_note := note_to_judge as MovingNote

	if tap_note != null:
		tap_note.was_judged = true
		tap_note.is_active = false
		report_result(tap_note, "tap_hit", judgment_name, current_time)
		tap_note.queue_free()
		return

	var hold_note := note_to_judge as HoldNoteMoving

	if hold_note != null:
		hold_note.register_head_judgment(
			judgment_name,
			current_time
		)


func report_result(note: Node, event_type: String, grade: String, time: float) -> void:
	var target: float = note.hit_time
	if event_type in ["hold_completed", "hold_released_early"]:
		target = note.end_time
	judged.emit({
		"note_id": note.note_id, "lane": note.lane,
		"note_type": "tap" if note is MovingNote else "hold",
		"judgment": grade, "timing_error": time - target,
		"judgment_time": time, "event_type": event_type
	})


func find_note_to_judge(lane: int, current_time: float) -> Node:
	var selected_non_bad_note: Node = null
	var selected_bad_note: Node = null
	var earliest_non_bad_hit_time: float = INF
	var earliest_bad_hit_time: float = INF

	for child: Node in notes_root.get_children():
		if not _is_judgeable_candidate(child, lane):
			continue

		var candidate_hit_time: float = _get_candidate_hit_time(child)
		var timing_error: float = current_time - candidate_hit_time
		var absolute_error: float = absf(timing_error)

		if timing_error < -BAD_WINDOW or timing_error > BAD_WINDOW:
			continue

		var is_bad_judgment: bool = (
			absolute_error > EXCELLENT_WINDOW
			and absolute_error <= BAD_WINDOW
		)

		if is_bad_judgment:
			if candidate_hit_time < earliest_bad_hit_time:
				earliest_bad_hit_time = candidate_hit_time
				selected_bad_note = child
		else:
			if candidate_hit_time < earliest_non_bad_hit_time:
				earliest_non_bad_hit_time = candidate_hit_time
				selected_non_bad_note = child

	if selected_non_bad_note != null:
		return selected_non_bad_note

	return selected_bad_note


func _is_judgeable_candidate(candidate: Node, lane: int) -> bool:
	var tap_note := candidate as MovingNote

	if tap_note != null:
		return (
			tap_note.lane == lane
			and not tap_note.was_judged
			and tap_note.is_active
		)

	var hold_note := candidate as HoldNoteMoving

	if hold_note != null:
		return (
			hold_note.lane == lane
			and hold_note.can_receive_head_judgment()
		)

	return false


func _get_candidate_hit_time(candidate: Node) -> float:
	var tap_note := candidate as MovingNote

	if tap_note != null:
		return tap_note.hit_time

	var hold_note := candidate as HoldNoteMoving

	if hold_note != null:
		return hold_note.hit_time

	return INF


func _notify_hold_notes_of_press(lane: int, press_time: float) -> void:
	for child: Node in notes_root.get_children():
		var hold_note := child as HoldNoteMoving

		if hold_note != null and hold_note.lane == lane:
			hold_note.handle_lane_pressed(press_time)


func _notify_hold_notes_of_release(lane: int, release_time: float) -> void:
	for child: Node in notes_root.get_children():
		var hold_note := child as HoldNoteMoving

		if hold_note != null and hold_note.lane == lane:
			hold_note.handle_lane_released(release_time)


func get_judgment_name(timing_error: float) -> String:
	var absolute_error: float = absf(timing_error)

	if absolute_error <= PERFECT_WINDOW:
		return "Perfect"

	if absolute_error <= ACCURATE_WINDOW:
		return "Accurate"

	if absolute_error <= EXCELLENT_WINDOW:
		return "Excellent"

	if absolute_error <= BAD_WINDOW:
		return "Bad"

	return "Outside"


func get_timing_direction(timing_error: float) -> String:
	if timing_error < 0.0:
		return "Early"

	if timing_error > 0.0:
		return "Late"

	return "Exact"


func _ensure_lane_states() -> void:
	if lane_pressed_states.size() == 16:
		return

	lane_pressed_states.resize(16)
	lane_pressed_states.fill(false)


func _is_valid_lane(lane: int) -> bool:
	if lane < 0 or lane > 15:
		push_error("NoteJudge: Lane must be between 0 and 15.")
		return false

	return true
