class_name NoteJudge
extends Node


const PERFECT_WINDOW: float = 0.03
# Not used for scoring.
# Used as an ultimate timing-accuracy evaluation.

const ACCURATE_WINDOW: float = 0.07
const EXCELLENT_WINDOW: float = 0.12

const BAD_WINDOW: float = 0.15
# A note becomes Miss after passing the late BAD_WINDOW.
# Pressing within this outer window gives a Bad judgment.


# Intentionally judges the earliest still-judgeable note on the lane.
# It does not select the note with the smallest absolute timing error.
# This preserves ordered stream judgment for dense same-lane patterns.

@export_category("References")
@export var gameplay_clock: GameplayClock
@export var notes_root: Node3D


func _ready() -> void:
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


func try_hit(lane: int) -> void:
	if not validate_references():
		return

	if not gameplay_clock.can_process_gameplay():
		return

	if lane < 0 or lane > 15:
		push_error("NoteJudge: Lane must be between 0 and 15.")
		return

	var current_time: float = get_current_gameplay_time()
	var note_to_judge: MovingNote = find_note_to_judge(
		lane,
		current_time
	)

	if note_to_judge == null:
		print("No judgeable note on lane ", lane)
		return

	var timing_error: float = current_time - note_to_judge.hit_time
	var judgment_name: String = get_judgment_name(timing_error)
	var timing_direction: String = get_timing_direction(timing_error)

	note_to_judge.was_judged = true
	note_to_judge.is_active = false

	print(
		timing_direction,
		" ",
		judgment_name,
		" on lane ",
		lane,
		". Gameplay time: ",
		current_time,
		". Hit time: ",
		note_to_judge.hit_time,
		". Timing error: ",
		timing_error,
		" seconds"
	)

	note_to_judge.queue_free()


func find_note_to_judge(
	lane: int,
	current_time: float
) -> MovingNote:
	var selected_non_bad_note: MovingNote = null
	var selected_bad_note: MovingNote = null

	var earliest_non_bad_hit_time: float = INF
	var earliest_bad_hit_time: float = INF

	for child: Node in notes_root.get_children():
		var note := child as MovingNote

		if note == null:
			continue

		if note.lane != lane:
			continue

		if note.was_judged or not note.is_active:
			continue

		var timing_error: float = current_time - note.hit_time
		var absolute_error: float = absf(timing_error)

		if timing_error < -BAD_WINDOW:
			continue

		if timing_error > BAD_WINDOW:
			continue

		var is_bad_judgment: bool = (
			absolute_error > EXCELLENT_WINDOW
			and absolute_error <= BAD_WINDOW
		)

		if is_bad_judgment:
			if note.hit_time < earliest_bad_hit_time:
				earliest_bad_hit_time = note.hit_time
				selected_bad_note = note
		else:
			if note.hit_time < earliest_non_bad_hit_time:
				earliest_non_bad_hit_time = note.hit_time
				selected_non_bad_note = note

	if selected_non_bad_note != null:
		return selected_non_bad_note

	return selected_bad_note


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
