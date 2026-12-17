@tool
extends Node3D


func _ready() -> void:
	var cells := get_node("../JudgmentSurface/Cells")
	var spawns := get_node("../NoteSpawnpoints")
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#bdbdbd")

	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for lane in range(16):
		var cell := cells.get_node("Cell%02d" % lane) as MeshInstance3D
		var spawn := spawns.get_node("Spawn%02d" % lane) as Marker3D
		lines.surface_add_vertex(to_local(cell.to_global(cell.get_aabb().get_center())))
		lines.surface_add_vertex(to_local(spawn.global_position))
	lines.surface_end()

	var guides := MeshInstance3D.new()
	guides.mesh = lines
	guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(guides)
