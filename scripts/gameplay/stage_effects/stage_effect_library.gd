class_name StageEffectLibrary
extends RefCounted


const NAMES := [
	"flash_cell", "flash_row", "flash_column", "flash_all", "cross_burst",
	"radial_wave", "scan", "inner_ring", "outer_ring", "inner_outer_alternation",
	"custom_pattern", "pattern_build", "color_wave"
]
const INNER := [5, 6, 9, 10]
const X := [1, 0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1, 0, 0, 1]


static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func validate(effect: String, p: Dictionary) -> String:
	if effect not in NAMES:
		return "unknown template " + effect
	for key: String in ["cell", "origin", "row", "column"]:
		var limit: int = 4 if key in ["row", "column"] else 16
		if p.has(key) and (not p[key] is int or p[key] < 0 or p[key] >= limit):
			return "invalid " + key
	if p.has("cells"):
		if not p.cells is Array:
			return "cells must be an array"
		for cell: Variant in p.cells:
			if not cell is int or cell < 0 or cell > 15:
				return "invalid cell in cells"
	for key: String in ["duration", "fade_in", "fade_out", "delay", "interval", "alpha", "brightness"]:
		if p.has(key) and (not number(p[key]) or p[key] < 0):
			return "invalid " + key
	if p.get("duration", 0.5) <= 0 or p.get("alpha", 0.3) > 1:
		return "invalid duration or alpha"
	if p.get("direction", "down") not in ["down", "up", "left", "right"]:
		return "invalid direction"
	for key: String in ["color", "end_color"]:
		if not p.has(key):
			continue
		if not p[key] is Color:
			return "invalid " + key
		var tint: Color = p[key]
		if not Vector4(tint.r, tint.g, tint.b, tint.a).is_finite():
			return "invalid " + key
	if effect in ["custom_pattern", "pattern_build"]:
		var pattern: Variant = p.get("pattern")
		if not pattern is Array or pattern.size() != 16:
			return "pattern requires 16 weights"
		for weight: Variant in pattern:
			if not number(weight) or weight < 0 or weight > 1:
				return "pattern weight outside 0..1"
	return ""


static func build(effect: String, p: Dictionary = {}) -> Array[Dictionary]:
	var error := validate(effect, p)
	if not error.is_empty():
		push_warning("StageEffectLibrary: " + error)
		return []
	var lights: Array[Dictionary] = []
	var origin: int = p.get("origin", p.get("cell", 5))
	var center := Vector2(origin % 4, floori(origin / 4.0))
	var direction: String = p.get("direction", "down")
	var interval: float = p.get("interval", 0.09)
	var duration: float = p.get("duration", 0.5)
	var attack: float = minf(duration, p.get("fade_in", 0.025))
	var release: float = minf(duration - attack, p.get("fade_out", 0.25))
	var ordinal: int = 0
	for cell: int in 16:
		if p.has("cells") and cell not in p.cells:
			continue
		var x: int = cell % 4
		var y: int = floori(cell / 4.0)
		var step: float = 0
		var weight: float = 1
		match effect:
			"flash_cell":
				if cell != origin:
					continue
			"flash_row":
				if y != p.get("row", int(center.y)):
					continue
			"flash_column":
				if x != p.get("column", int(center.x)):
					continue
			"flash_all":
				pass
			"cross_burst":
				if x != center.x and y != center.y:
					continue
				step = center.distance_to(Vector2(x, y))
			"radial_wave":
				step = center.distance_to(Vector2(x, y))
			"scan", "color_wave":
				match direction:
					"down": step = y
					"up": step = 3 - y
					"right": step = x
					"left": step = 3 - x
			"inner_ring":
				if cell not in INNER:
					continue
			"outer_ring":
				if cell in INNER:
					continue
			"inner_outer_alternation":
				step = 0 if cell in INNER else 1
			"custom_pattern", "pattern_build":
				weight = p.pattern[cell]
				if weight == 0:
					continue
				if effect == "pattern_build":
					step = ordinal
					ordinal += 1
		var light := {
			"cell": cell, "color": p.get("color", Color("318aff")),
			"brightness": p.get("brightness", 1.0) * weight, "alpha": p.get("alpha", 0.3),
			"delay": p.get("delay", 0.0) + interval * step,
			"fade_in": attack, "hold": duration - attack - release, "fade_out": release
		}
		if effect == "color_wave":
			light.end_color = p.get("end_color", Color("bb51ff"))
		elif p.has("end_color"):
			light.end_color = p.end_color
		lights.append(light)
	# Earlier strokes stay up until the last stroke finishes.
	if effect == "pattern_build":
		for light: Dictionary in lights:
			light.hold += lights.back().delay - light.delay
	if effect == "inner_outer_alternation":
		for i: int in lights.size():
			var repeat := lights[i].duplicate()
			repeat.delay += 2.0 * interval
			lights.append(repeat)
	return lights
