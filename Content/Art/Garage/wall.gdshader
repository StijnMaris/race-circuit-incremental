shader_type canvas_item;

uniform sampler2D tile : repeat_enable, filter_nearest_mipmap;
uniform vec2 tile_size = vec2(512.0, 512.0);
uniform vec2 pan = vec2(0.0);
uniform float zoom = 1.0;
uniform vec3 darken_color : source_color = vec3(0.11, 0.043, 0.016);
uniform float darken : hint_range(0.0, 1.0) = 0.5;
uniform vec2 light_center = vec2(676.0, 590.0);
uniform vec2 light_radius = vec2(1150.0, 900.0);
uniform vec4 light_color : source_color = vec4(1.0, 0.725, 0.353, 0.22);
uniform vec4 edge_color : source_color = vec4(0.039, 0.012, 0.0, 0.4);

varying vec2 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 color = texture(tile, (local_position - pan) / (zoom * tile_size)).rgb;
	color = mix(color, darken_color, darken);
	float reach = length((local_position - light_center) / light_radius);
	color = mix(color, light_color.rgb, light_color.a * (1.0 - clamp(reach / 0.6, 0.0, 1.0)));
	color = mix(color, edge_color.rgb, edge_color.a * clamp((reach - 0.6) / 0.4, 0.0, 1.0));
	COLOR = vec4(color, 1.0);
}
