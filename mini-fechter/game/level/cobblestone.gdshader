shader_type canvas_item;

// Subtle cobblestone: thin joints, gentle value variation.
// Stays in the background so buildings and fighters read first.

uniform vec4 stone_tint : source_color = vec4(0.38, 0.37, 0.34, 1.0);
uniform vec4 grout_tint : source_color = vec4(0.30, 0.29, 0.27, 1.0);
uniform float cell_size = 18.0;
uniform float grout_width = 0.06;
uniform float tint_variation = 0.05;

varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec2 hash2(vec2 cell) {
	return fract(vec2(sin(cell.x * 127.1 + cell.y * 311.7),
			sin(cell.x * 269.5 + cell.y * 183.3)) * 43758.5453);
}

void fragment() {
	vec2 base = world_position / cell_size;
	vec2 cell = floor(base);
	vec2 local = fract(base);
	vec2 nearest = vec2(0.0);
	vec2 first = vec2(8.0);
	vec2 second = vec2(8.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 point = offset + hash2(cell + offset);
			vec2 delta = point - local;
			float distance = dot(delta, delta);
			if (distance < first.x) {
				second = first;
				first = vec2(distance, 0.0);
				nearest = hash2(cell + offset);
			} else if (distance < second.x) {
				second = vec2(distance, 0.0);
			}
		}
	}
	float edge = sqrt(second.x) - sqrt(first.x);
	float mortar = smoothstep(grout_width, grout_width + 0.04, edge);
	float shade = 1.0 + (nearest.x - 0.5) * tint_variation;
	vec3 stone = stone_tint.rgb * shade;
	COLOR.rgb = mix(grout_tint.rgb, stone, mortar);
	COLOR.a = 1.0;
}
