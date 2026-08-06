class_name CellApproachCueController
extends Node

const MIN_VISIBLE_INTENSITY: float = 0.001

@export_category("References")

## Any Node that provides get_gameplay_time() -> float.
## When omitted, the controller uses its own runtime clock.
@export var gameplay_clock: Node

## The CellApproachCues Node3D created by cell_approach_cue_generator.gd.
@export var cue_root: Node3D


@export_category("Cue Timing")

## Seconds before hit_time at which a Cue begins to brighten.
@export_range(0.01, 2.0, 0.01)
var cue_lead_time: float = 0.50

## Seconds after hit_time during which an unresolved Cue fades out.
@export_range(0.01, 2.0, 0.01)
var cue_fade_time: float = 0.30

## Fade duration used when resolve_note() removes a judged or missed note.
@export_range(0.0, 1.0, 0.01)
var resolved_fade_time: float = 0.22


@export_category("Cue Output")

@export_range(1, 64, 1)
var lane_count: int = 16

## Controls the strength of the Cue material at its brightest point.
## 1.0 shows the original material without extra transparency.
@export_range(0.0, 1.0, 0.01)
var maximum_visible_strength: float = 1.0

## Values below 1.0 make the dim part of the fade easier to see. This is
## useful for emissive materials, whose glow can otherwise appear suddenly.
@export_range(0.1, 2.0, 0.05)
var visual_response_power: float = 0.55

## When a Cue uses StandardMaterial3D, fade its Emission Energy together with
## its Albedo Alpha. Disable this only when another system controls emission.
@export var fade_standard_material_emission: bool = true

## Optional ShaderMaterial uniform. A custom ShaderMaterial needs a float
## uniform that multiplies both ALPHA and EMISSION when using Mobile renderer.
@export var shader_intensity_parameter: StringName = &""

var _next_note_id: int = 1
var _active_notes: Array[Dictionary] = []
var _release_fades: Array[Dictionary] = []
var _fallback_time: float = 0.0
var _last_lane_intensities: PackedFloat32Array = PackedFloat32Array()
var _cue_materials: Array[StandardMaterial3D] = []
var _base_alphas: PackedFloat32Array = PackedFloat32Array()
var _base_emission_energies: PackedFloat32Array = PackedFloat32Array()
var _visuals_ready: bool = false


func _ready() -> void:
	if gameplay_clock == null:
		push_warning(
			(
				"CellApproachCueController: Gameplay Clock has not "
				+ "been assigned. Falling back to local runtime time."
			)
		)

	if cue_root == null:
		push_error(
			"CellApproachCueController: Cue Root has not been assigned."
		)

	_last_lane_intensities.resize(lane_count)
	_last_lane_intensities.fill(-1.0)
	_cue_materials.resize(lane_count)
	_base_alphas.resize(lane_count)
	_base_emission_energies.resize(lane_count)
	call_deferred("_finish_visual_setup")


func _process(delta: float) -> void:
	_fallback_time += delta
	if not _visuals_ready:
		return

	var current_time: float = _get_current_time()
	var lane_intensities: PackedFloat32Array = PackedFloat32Array()
	lane_intensities.resize(lane_count)
	lane_intensities.fill(0.0)

	_update_registered_note_contributions(current_time, lane_intensities)
	_update_release_fade_contributions(current_time, lane_intensities)
	
	for lane_index in range(lane_count):
		_set_lane_intensity(lane_index, lane_intensities[lane_index])


## Registers one note and returns an id that should be retained by the caller.
## Calling this early is safe: the Cue remains hidden until cue_lead_time.
func register_note(lane_index: int, hit_time: float) -> int:
	if not _is_valid_lane(lane_index):
		push_warning(
			"CellApproachCueController rejected lane %d; valid range is 0-%d."
			% [lane_index, lane_count - 1]
		)
		return -1

	var note_id: int = _next_note_id
	_next_note_id += 1
	_active_notes.append({
		"id": note_id,
		"lane": lane_index,
		"hit_time": hit_time,
	})
	return note_id


## Convenience overload for a chart event containing lane and hit_time.
func register_event(event: Dictionary) -> int:
	if not event.has("lane") or not event.has("hit_time"):
		push_warning(
			"CellApproachCueController needs both lane and hit_time in an event."
		)
		return -1
	return register_note(int(event["lane"]), float(event["hit_time"]))


## Removes a registered note. By default, its current Cue strength fades out
## briefly instead of disappearing in one frame.
func resolve_note(note_id: int, use_fade: bool = true) -> void:
	var current_time: float = _get_current_time()
	for index in range(_active_notes.size() - 1, -1, -1):
		var note: Dictionary = _active_notes[index]
		if int(note["id"]) != note_id:
			continue

		if use_fade and resolved_fade_time > 0.0:
			var current_intensity: float = _get_note_cue_intensity(
				current_time,
				float(note["hit_time"])
			)
			if current_intensity > MIN_VISIBLE_INTENSITY:
				_release_fades.append({
					"lane": int(note["lane"]),
					"start_time": current_time,
					"start_intensity": current_intensity,
					"duration": resolved_fade_time,
				})

		_active_notes.remove_at(index)
		return


func unregister_note(note_id: int, use_fade: bool = true) -> void:
	resolve_note(note_id, use_fade)


func clear_registered_notes(use_fade: bool = false) -> void:
	if use_fade:
		var ids: Array[int] = []
		for note in _active_notes:
			ids.append(int(note["id"]))
		for note_id in ids:
			resolve_note(note_id, true)
	else:
		_active_notes.clear()
		_release_fades.clear()
		_set_all_lane_intensities(0.0, true)


func get_lane_intensity(lane_index: int) -> float:
	if not _is_valid_lane(lane_index):
		return 0.0
	if lane_index >= _last_lane_intensities.size():
		return 0.0
	return maxf(_last_lane_intensities[lane_index], 0.0)


func _update_registered_note_contributions(
	current_time: float,
	lane_intensities: PackedFloat32Array
) -> void:
	for index in range(_active_notes.size() - 1, -1, -1):
		var note: Dictionary = _active_notes[index]
		var lane_index: int = int(note["lane"])
		var hit_time: float = float(note["hit_time"])

		if current_time > hit_time + cue_fade_time:
			_active_notes.remove_at(index)
			continue

		var intensity: float = _get_note_cue_intensity(
			current_time,
			hit_time
		)
		lane_intensities[lane_index] = maxf(
			lane_intensities[lane_index],
			intensity
		)


func _update_release_fade_contributions(
	current_time: float,
	lane_intensities: PackedFloat32Array
) -> void:
	for index in range(_release_fades.size() - 1, -1, -1):
		var fade: Dictionary = _release_fades[index]
		var duration: float = maxf(float(fade["duration"]), 0.0001)
		var progress: float = (
			(current_time - float(fade["start_time"])) / duration
		)
		if progress >= 1.0:
			_release_fades.remove_at(index)
			continue

		var intensity: float = float(fade["start_intensity"]) * (
			1.0 - smoothstep(0.0, 1.0, clampf(progress, 0.0, 1.0))
		)
		var lane_index: int = int(fade["lane"])
		lane_intensities[lane_index] = maxf(
			lane_intensities[lane_index],
			intensity
		)

func _get_note_cue_intensity(
	current_time: float,
	hit_time: float
) -> float:
	var time_from_hit: float = current_time - hit_time

	if time_from_hit < -cue_lead_time:
		return 0.0

	if time_from_hit <= 0.0:
		var rise_progress: float = (
			time_from_hit + cue_lead_time
		) / cue_lead_time
		return smoothstep(0.0, 1.0, clampf(rise_progress, 0.0, 1.0))

	if time_from_hit <= cue_fade_time:
		var fade_progress: float = time_from_hit / cue_fade_time
		return 1.0 - smoothstep(
			0.0,
			1.0,
			clampf(fade_progress, 0.0, 1.0)
		)

	return 0.0


func _set_all_lane_intensities(intensity: float, force: bool) -> void:
	for lane_index in range(lane_count):
		_set_lane_intensity(lane_index, intensity, force)


func _set_lane_intensity(
	lane_index: int,
	intensity: float,
	force: bool = false
) -> void:
	if lane_index >= _last_lane_intensities.size():
		return

	var clamped_intensity: float = clampf(intensity, 0.0, 1.0)
	if (
		not force
		and is_equal_approx(
			_last_lane_intensities[lane_index],
			clamped_intensity
		)
	):
		return
	var cue: MeshInstance3D = _get_cue(lane_index)
	if cue == null:
		return
	_last_lane_intensities[lane_index] = clamped_intensity

	var visible_strength: float = clampf(
		pow(clamped_intensity, visual_response_power)
		* maximum_visible_strength,
		0.0,
		1.0
	)
	cue.visible = visible_strength > MIN_VISIBLE_INTENSITY

	var cue_material: StandardMaterial3D = _cue_materials[lane_index]
	if cue_material != null:
		# Direct material fading is reliable for emissive transparent Cues and
		# avoids an Alpha Scissor material turning the envelope into an on/off
		# threshold.
		cue.transparency = 0.0
		var faded_color: Color = cue_material.albedo_color
		faded_color.a = _base_alphas[lane_index] * visible_strength
		cue_material.albedo_color = faded_color

		if fade_standard_material_emission:
			cue_material.emission_energy_multiplier = (
				_base_emission_energies[lane_index]
				* visible_strength
			)
	else:
		# ShaderMaterial and other material types keep the universal fallback.
		cue.transparency = 1.0 - visible_strength

	_set_optional_shader_intensity(cue, visible_strength)


func _finish_visual_setup() -> void:
	_prepare_cue_materials()
	_set_all_lane_intensities(0.0, true)
	_validate_cue_nodes()
	_visuals_ready = true


func _prepare_cue_materials() -> void:
	for lane_index: int in range(lane_count):
		var cue: MeshInstance3D = _get_cue(lane_index)
		if cue == null or cue.mesh == null:
			continue
		if cue.mesh.get_surface_count() <= 0:
			continue

		var source_material: Material = cue.get_active_material(0)
		if not (source_material is StandardMaterial3D):
			if (
				shader_intensity_parameter == &""
				or shader_intensity_parameter == &"&"
			):
				push_warning(
					(
						"CellApproachCueController: Cue%02d does not use "
						+ "StandardMaterial3D. Mobile renderer requires a "
						+ "Shader Intensity Parameter for continuous fading."
					)
					% lane_index
				)
			continue

		var unique_material: StandardMaterial3D = (
			(source_material as StandardMaterial3D).duplicate(false)
			as StandardMaterial3D
		)
		if unique_material == null:
			continue

		# Alpha Scissor is intentionally replaced: it clips intermediate Alpha
		# and therefore cannot display a continuous fade.
		unique_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		unique_material.resource_local_to_scene = true
		cue.material_override = unique_material
		cue.transparency = 0.0

		_cue_materials[lane_index] = unique_material
		_base_alphas[lane_index] = unique_material.albedo_color.a
		_base_emission_energies[lane_index] = (
			unique_material.emission_energy_multiplier
		)


func _set_optional_shader_intensity(
	cue: MeshInstance3D,
	intensity: float
) -> void:
	if (
		shader_intensity_parameter == &""
		or shader_intensity_parameter == &"&"
		or cue.mesh == null
	):
		return
	if cue.mesh.get_surface_count() <= 0:
		return

	var material: Material = cue.get_active_material(0)
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter(
			shader_intensity_parameter,
			intensity
		)


func _get_cue(lane_index: int) -> MeshInstance3D:
	if not is_instance_valid(cue_root):
		return null

	if cue_root.has_method("get_cue"):
		return cue_root.call("get_cue", lane_index) as MeshInstance3D

	var cue_name: StringName = StringName("Cue%02d" % lane_index)
	return cue_root.get_node_or_null(NodePath(cue_name)) as MeshInstance3D


func _get_current_time() -> float:
	if is_instance_valid(gameplay_clock):
		if gameplay_clock.has_method("get_gameplay_time"):
			return float(gameplay_clock.call("get_gameplay_time"))
	return _fallback_time


func _validate_cue_nodes() -> void:
	if not is_instance_valid(cue_root):
		return

	for lane_index: int in range(lane_count):
		if _get_cue(lane_index) == null:
			push_warning(
				(
					"CellApproachCueController: Cue%02d could not be "
					+ "found under Cue Root."
				)
				% lane_index
			)


func _is_valid_lane(lane_index: int) -> bool:
	return lane_index >= 0 and lane_index < lane_count
