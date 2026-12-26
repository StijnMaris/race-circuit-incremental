shader_type canvas_item;

// Areas are in art pixels: centre x, centre y, half width, half height.
uniform vec4 left_wheel = vec4(0.0);
uniform vec4 right_wheel = vec4(0.0);
uniform vec2 left_pivot = vec2(0.0);
uniform vec2 right_pivot = vec2(0.0);
uniform vec4 left_opening = vec4(0.0);
uniform vec4 right_opening = vec4(0.0);
uniform vec4 left_knuckle = vec4(0.0);
uniform vec4 right_knuckle = vec4(0.0);
uniform vec4 left_yoke = vec4(0.0);
uniform vec4 right_yoke = vec4(0.0);
// Rods are: moving end x, fixed end x, centre y, half height.
uniform vec4 left_rod = vec4(0.0);
uniform vec4 right_rod = vec4(0.0);
uniform float arm_column = 0.0;
uniform float ackermann = 0.35;
uniform vec4 gap_colour : source_color = vec4(0.0);
uniform vec4 steering_wheel = vec4(0.0);
uniform float steering_wheel_ratio = 1.6;

uniform vec4 left_rear_wheel = vec4(0.0);
uniform vec4 right_rear_wheel = vec4(0.0);

instance uniform float steer = 0.0;
instance uniform float roll_phase = 0.0;

const float TREAD_BLOCK = 4.0;
const float GROOVE_SPACING = 0.6;
const float GROOVE_WIDTH = 0.25;
const float EDGE_WIDTH = 0.2;
const float GROOVE_SHADE = 0.6;
const float EDGE_SHADE = 1.2;
const float CHEVRON = 0.35;
const vec2 TREAD_REACH = vec2(0.72, 0.9);
const float SOLID_ALPHA = 0.9;
const float SHADOW_ALPHA = 0.45;
const float EDGE_MARGIN = 6.0;
const float ARM_FADE_RADIUS = 1.25;

varying vec4 tint;

vec2 turned(vec2 point, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(point.x * c - point.y * s, point.x * s + point.y * c);
}

bool inside(vec2 point, vec4 area) {
	return all(lessThan(abs(point - area.xy), area.zw));
}

bool inside_grown(vec2 point, vec4 area) {
	return area.z > 0.0 && inside(point, area + vec4(0.0, 0.0, vec2(EDGE_MARGIN)));
}

bool is_rubber(vec4 colour) {
	float brightest = max(colour.r, max(colour.g, colour.b));
	float darkest = min(colour.r, min(colour.g, colour.b));
	return colour.a >= SOLID_ALPHA && brightest > 0.1 && brightest < 0.5 && brightest - darkest < 0.08;
}

float tread_shade(vec2 point, vec4 tyre) {
	vec2 block = (floor(point / TREAD_BLOCK) + 0.5) * TREAD_BLOCK;
	vec2 across = (block - tyre.xy) / tyre.zw;
	if (any(greaterThan(abs(across), TREAD_REACH))) {
		return 1.0;
	}
	float turn = asin(across.y) - abs(across.x) * CHEVRON;
	float groove = fract(turn / GROOVE_SPACING + roll_phase);
	if (groove < GROOVE_WIDTH) {
		return GROOVE_SHADE;
	}
	return groove < GROOVE_WIDTH + EDGE_WIDTH ? EDGE_SHADE : 1.0;
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 source = pixel;

	if (steering_wheel.z > 0.0) {
		vec2 rim = (pixel - steering_wheel.xy) / steering_wheel.zw;
		float grip = 1.0 - smoothstep(1.0, ARM_FADE_RADIUS, length(rim));
		source = steering_wheel.xy + turned(rim, -steer * steering_wheel_ratio * grip) * steering_wheel.zw;
	}
	vec4 art = texture(TEXTURE, source * TEXTURE_PIXEL_SIZE);

	bool is_left = UV.x < 0.5;
	float inboard = is_left ? 1.0 : -1.0;
	vec4 wheel = is_left ? left_wheel : right_wheel;
	vec2 pivot = is_left ? left_pivot : right_pivot;
	vec4 opening = is_left ? left_opening : right_opening;
	vec4 knuckle = is_left ? left_knuckle : right_knuckle;
	vec4 yoke = is_left ? left_yoke : right_yoke;
	vec4 rod = is_left ? left_rod : right_rod;
	vec4 rear_wheel = is_left ? left_rear_wheel : right_rear_wheel;
	vec2 tyre_point = source;
	bool is_replaced = false;

	if (wheel.z > 0.0 && steer != 0.0 && !inside(pixel, yoke)) {
		float slope = tan(steer);
		float angle = atan(slope / (1.0 + inboard * ackermann * slope));

		bool was_moving_part = inside(pixel, wheel) || inside(pixel, knuckle);
		bool is_soft_edge = art.a > SHADOW_ALPHA && art.a < SOLID_ALPHA && (inside_grown(pixel, wheel) || inside_grown(pixel, knuckle));
		bool is_vacated = is_soft_edge || (was_moving_part && art.a >= SOLID_ALPHA);
		if (is_vacated) {
			art = gap_colour;
			is_replaced = true;
			if (arm_column > 0.0 && (pixel.x - pivot.x) * inboard > 0.0) {
				float column = wheel.x + inboard * (wheel.z + arm_column);
				art = texture(TEXTURE, vec2(column, pixel.y) * TEXTURE_PIXEL_SIZE);
			}
		}

		if (rod.w > 0.0 && abs(pixel.y - rod.z) < rod.w) {
			float moved_end = rod.x - sin(angle) * (rod.z - pivot.y);
			float along = (pixel.x - rod.y) / (moved_end - rod.y);
			float along_original = (pixel.x - rod.y) / (rod.x - rod.y);
			if (along >= 0.0 && along <= 1.0) {
				vec4 rod_art = texture(TEXTURE, vec2(mix(rod.y, rod.x, along), pixel.y) * TEXTURE_PIXEL_SIZE);
				if (rod_art.a >= SOLID_ALPHA || along_original <= 1.0) {
					art = rod_art;
					is_replaced = true;
				}
			} else if (along > 1.0 && along_original <= 1.0) {
				art = gap_colour;
				is_replaced = true;
			}
		}

		vec2 part_source = pivot + turned(pixel - pivot, -angle);
		vec4 part = texture(TEXTURE, part_source * TEXTURE_PIXEL_SIZE);
		bool on_part = (inside(part_source, wheel) || inside(part_source, knuckle)) && !inside(part_source, yoke) && part.a >= SOLID_ALPHA;
		if (on_part && (is_vacated || art.a < SOLID_ALPHA || inside(pixel, opening))) {
			art = part;
			tyre_point = part_source;
			is_replaced = false;
		}
	}

	vec4 tyre = inside(tyre_point, wheel) ? wheel : rear_wheel;
	if (tyre.z > 0.0 && inside(tyre_point, tyre) && !is_replaced && is_rubber(art)) {
		art.rgb *= tread_shade(tyre_point, tyre);
	}
	COLOR = art * tint;
}
