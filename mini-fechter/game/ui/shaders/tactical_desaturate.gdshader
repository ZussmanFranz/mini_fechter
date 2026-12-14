shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 captain_screen_uv = vec2(0.5, 0.5);
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform float comms_radius_px = 400.0;
uniform float feather_px = 28.0;
uniform float desaturation : hint_range(0.0, 1.0) = 0.85;
uniform float outside_brightness : hint_range(0.0, 1.0) = 0.55;
uniform vec4 ring_color : source_color = vec4(0.4, 0.85, 1.0, 0.45);
uniform float ring_width = 2.0;

void fragment() {
	vec4 src = texture(screen_texture, SCREEN_UV);
	if (intensity <= 0.001) {
		COLOR = src;
	} else {
		vec2 pixel_pos = SCREEN_UV * viewport_size;
		vec2 center_px = captain_screen_uv * viewport_size;
		float dist = distance(pixel_pos, center_px);
		float outside = smoothstep(comms_radius_px - feather_px, comms_radius_px + feather_px, dist);

		float luma = dot(src.rgb, vec3(0.299, 0.587, 0.114));
		vec3 gray = vec3(luma);
		vec3 dimmed = mix(src.rgb, gray, desaturation) * outside_brightness;
		vec3 graded = mix(src.rgb, dimmed, outside);

		float half_w = max(ring_width * 0.5, 0.5);
		float ring = 1.0 - smoothstep(half_w - 0.75, half_w + 0.75, abs(dist - comms_radius_px));
		graded = mix(graded, ring_color.rgb, ring * ring_color.a);

		COLOR = vec4(mix(src.rgb, graded, intensity), src.a);
	}
}