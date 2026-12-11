shader_type canvas_item;

uniform vec4 marker_color : source_color = vec4(0.35, 0.95, 0.65, 0.95);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float ring_radius : hint_range(0.1, 0.48) = 0.38;
uniform float ring_thickness : hint_range(0.01, 0.15) = 0.045;
uniform float inner_glow : hint_range(0.0, 1.0) = 0.28;
uniform float segments = 4.0;
uniform float gap_ratio : hint_range(0.0, 0.8) = 0.22;
uniform float spin_speed = 0.8;
uniform float pulse_speed = 2.5;
uniform float unscaled_time = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float r = length(centered);
	float angle = atan(centered.y, centered.x) + unscaled_time * spin_speed;

	float pulse = 1.0 + 0.04 * sin(unscaled_time * pulse_speed);
	float target_r = ring_radius * pulse;
	float ring_dist = abs(r - target_r);
	float ring = 1.0 - smoothstep(ring_thickness * 0.5, ring_thickness * 0.5 + 0.02, ring_dist);

	float seg_mask = 1.0;
	if (segments >= 1.0 && gap_ratio > 0.001) {
		float sector = fract((angle / TAU) * segments);
		float edge = 0.04;
		float lo = smoothstep(gap_ratio * 0.5 - edge, gap_ratio * 0.5 + edge, sector);
		float hi = 1.0 - smoothstep(1.0 - gap_ratio * 0.5 - edge, 1.0 - gap_ratio * 0.5 + edge, sector);
		seg_mask = lo * hi;
	}

	float glow = (1.0 - smoothstep(0.0, target_r, r)) * inner_glow;
	float alpha = clamp(ring * seg_mask + glow, 0.0, 1.0) * marker_color.a * opacity;
	COLOR = vec4(marker_color.rgb, alpha);
}