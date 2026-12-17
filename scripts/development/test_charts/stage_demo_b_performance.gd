extends RefCounted


const BLUE := Color("238aff")
const CYAN := Color("28edff")
const VIOLET := Color("9752ff")


static func get_phrases() -> Array[Dictionary]:
	var columns: Array[Dictionary] = []
	for i: int in 4:
		columns.append(_hit("column%d" % i, [i + 1], [
			_fx("flash_column", BLUE, [3.94, 3.06, 1.94, 1.06][i],
				{"column": i, "alpha": 0.21, "fade_out": 0.42}),
			_fx("scan", CYAN, 0.36, {"cells": [i, i + 4, i + 8, i + 12]})
		]))

	var fold := [
		_hit("left", [5], [_fx("flash_column", CYAN, 1.65, {"column": 0})]),
		_hit("right", [6], [_fx("flash_column", CYAN, 1.15, {"column": 3})]),
		_hit("join", [7, 8], [
			_fx("scan", BLUE, 0.6, {"direction": "right", "cells": [0, 1, 4, 5, 8, 9, 12, 13]}),
			_fx("scan", BLUE, 0.6, {"direction": "left", "cells": [2, 3, 6, 7, 10, 11, 14, 15]}),
			_fx("inner_ring", VIOLET, 2.24, {"delay": 0.12, "alpha": 0.2})
		]),
		_hit("cross_l", [9], [_fx("cross_burst", CYAN, 0.52, {"origin": 5})]),
		_hit("cross_r", [10], [_fx("cross_burst", CYAN, 0.45, {"origin": 6})]),
		_hit("frame", [11, 12], [_fx("outer_ring", VIOLET, 0.58)])
	]

	var sustain := [
		_hit("head", [13], [_fx("cross_burst", CYAN, 0.36, {"origin": 8})]),
		{"node_id": "pedal", "note_ids": [13], "trigger": "sustain",
			"effects": [_fx("flash_all", BLUE, 3.375, {"alpha": 0.15, "fade_out": 0.18})]},
		{"node_id": "pulse", "note_ids": [13], "trigger": "sustain",
			"offset": 0.5, "end_offset": 3.25,
			"effects": [_fx("inner_outer_alternation", VIOLET, 0.52,
				{"interval": 0.5, "alpha": 0.18, "fade_out": 0.4})]},
		{"node_id": "lift", "note_ids": [13], "trigger": "complete",
			"effects": [_fx("radial_wave", CYAN, 0.36, {"origin": 8, "interval": 0.06})]}
	]
	for i: int in 4:
		sustain.append(_hit("stroke%d" % i, [14 + i], [
			_fx("flash_row", CYAN, [2.62, 2.12, 1.49, 0.62][i],
				{"row": [2, 1, 0, 3][i], "alpha": 0.24})
		]))

	# Accumulate mirrored corners, then paint the four inner cells.
	var finale: Array[Dictionary] = []
	var strokes := [[0, 15], [3, 12], [5], [6], [9], [10]]
	for i: int in strokes.size():
		finale.append(_hit("star%d" % i, [18 + i], [
			_fx("flash_all", VIOLET if i < 2 else CYAN,
				[3.65, 3.15, 2.525, 2.025, 1.65, 1.15][i], {"cells": strokes[i]})
		]))
	finale.append(_hit("resolve", [24, 25], [
		_fx("inner_ring", Color.WHITE, 0.34, {"alpha": 0.24}),
		_fx("color_wave", CYAN, 0.64, {"direction": "up", "end_color": VIOLET,
			"interval": 0.055, "fade_out": 0.45}),
		_fx("outer_ring", Color("ff4268"), 0.52, {"delay": 0.26, "alpha": 0.23, "fade_out": 0.4})
	]))
	return [
		{"phrase_id": "columns", "start": 0.0, "end": 4.075, "nodes": columns},
		{"phrase_id": "fold", "start": 4.075, "end": 8.075, "nodes": fold},
		{"phrase_id": "sustain", "start": 8.075, "end": 12.075, "nodes": sustain},
		{"phrase_id": "finale", "start": 12.075, "end": 16.375, "nodes": finale}
	]


static func _hit(id: String, ids: Array, effects: Array) -> Dictionary:
	return {"node_id": id, "note_ids": ids, "effects": effects}


static func _fx(effect: String, color: Color, duration: float, params: Dictionary = {}) -> Dictionary:
	return {"effect": effect, "params": params.merged({"color": color, "duration": duration})}
