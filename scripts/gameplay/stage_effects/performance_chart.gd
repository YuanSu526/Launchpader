extends RefCounted


const Library := preload("res://scripts/gameplay/stage_effects/stage_effect_library.gd")

var warnings: Array[String] = []
var _notes := {}
var _groups := {}


func compile(phrases: Variant, chart: ChartPlayer) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	warnings.clear()
	_notes.clear()
	_groups.clear()
	if not phrases is Array:
		warnings.append("get_phrases() must return an Array")
		return output
	for note: Dictionary in chart.chart_events:
		_notes[note.note_id] = note
	var seen := {}
	for phrase: Variant in phrases:
		if not phrase is Dictionary or not phrase.get("nodes") is Array:
			warnings.append("Expected phrase with nodes array")
			continue
		var id := _id(phrase.get("phrase_id"))
		if id.is_empty() or seen.has(id):
			warnings.append("Invalid or duplicate phrase_id: " + id)
			continue
		if not Library.number(phrase.get("start")) or not Library.number(phrase.get("end")) \
				or phrase.end <= phrase.start:
			warnings.append(id + ": invalid phrase start/end")
			continue
		seen[id] = true
		var first: float = phrase.start + chart.chart_offset
		var last: float = phrase.end + chart.chart_offset
		for node: Variant in phrase.nodes:
			if not node is Dictionary:
				warnings.append(id + ": expected node Dictionary")
				continue
			var node_id := _id(node.get("node_id"))
			var cue := {"phrase": id, "group": "node/" + node_id, "until": last,
				"ids": [], "clear": [], "lights": []}
			var error := _compile_node(node_id, node, cue, first)
			if not error.is_empty():
				warnings.append("%s/%s: %s" % [id, node_id, error])
				continue
			_groups[node_id] = id
			output.append(cue)
	output.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return output


func _id(value: Variant) -> String:
	return str(value) if value is String or value is int else ""


func _compile_node(id: String, node: Dictionary, cue: Dictionary, first: float) -> String:
	if id.is_empty() or _groups.has(id):
		return "invalid or duplicate node_id"
	if not node.get("note_ids") is Array or node.note_ids.is_empty():
		return "missing note_ids"
	for value: Variant in node.note_ids:
		var key := _id(value)
		if not _notes.has(key) or key in cue.ids:
			return "unknown or repeated note_id " + key
		var time: float = _notes[key].hit_time
		if not cue.ids.is_empty() and absf(cue.time - time) > ChartPlayer.CHORD_TIME_QUANTIZATION:
			return "chord notes must be simultaneous"
		cue.ids.append(key)
		cue.time = time
	cue.trigger = node.get("trigger", "hit")
	if cue.trigger not in ["hit", "sustain", "complete"]:
		return "unknown trigger"
	if cue.trigger != "hit":
		var note: Dictionary = _notes[cue.ids[0]]
		if cue.ids.size() != 1 or note.note_type != "hold":
			return "sustain/complete requires one Hold"
		if cue.trigger == "complete":
			cue.time = note.end_time
		else:
			var begin: Variant = node.get("offset", 0.0)
			var finish: Variant = node.get("end_offset", note.end_time - note.hit_time)
			if not Library.number(begin) or not Library.number(finish) or begin < 0 \
					or finish <= begin or finish > note.end_time - note.hit_time + 0.00001:
				return "invalid Hold interval"
			cue.time += begin
			cue.until = minf(cue.until, note.hit_time + finish)
	if cue.time < first - 0.00001 or cue.time >= cue.until:
		return "trigger outside phrase"
	if not node.get("clear", []) is Array:
		return "clear requires earlier node IDs"
	for target: Variant in node.get("clear", []):
		if _groups.get(_id(target)) != cue.phrase:
			return "clear requires earlier node in this phrase"
		cue.clear.append("node/" + _id(target))
	if not node.get("effects") is Array or node.effects.is_empty():
		return "missing effects array"
	for spec: Variant in node.effects:
		if not spec is Dictionary or not spec.get("effect") is String \
				or not spec.get("params", {}) is Dictionary:
			return "expected effect name and params Dictionary"
		var params: Dictionary = spec.get("params", {})
		var error := Library.validate(spec.effect, params)
		if not error.is_empty():
			return error
		cue.lights.append_array(Library.build(spec.effect, params))
	return ""
