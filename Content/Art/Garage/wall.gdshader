shader_type canvas_item;

uniform sampler2D tile : repeat_enable, filter_linear_mipmap;
uniform vec2 tile_size = vec2(26.0, 26.0);
uniform vec2 pan = vec2(0.0);
uniform float zoom = 1.0;

varying vec2 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	COLOR = texture(tile, (local_position - pan) / (zoom * tile_size));
}
