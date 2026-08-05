shader_type spatial;

render_mode unshaded, cull_disabled;

uniform vec4 border_color : source_color = vec4(
	0.2,
	0.9,
	1.0,
	1.0
);

uniform float border_width : hint_range(
	0.01,
	0.49
) = 0.05;

uniform float emission_energy : hint_range(
	0.0,
	10.0
) = 3.0;

instance uniform float chord_opacity : hint_range(
	0.0,
	1.0
) = 1.0;


void fragment() {
	float distance_to_edge = min(
		min(UV.x, 1.0 - UV.x),
		min(UV.y, 1.0 - UV.y)
	);

	if (distance_to_edge > border_width) {
		discard;
	}

	ALBEDO = border_color.rgb;
	EMISSION = border_color.rgb * emission_energy;
	ALPHA = border_color.a * chord_opacity;
}