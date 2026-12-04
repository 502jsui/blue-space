shader_type canvas_item;
render_mode unshaded;

uniform sampler2D seabed : source_color, filter_linear, repeat_enable;
uniform vec2 map_pixel_size;
uniform float shallow_distance;
uniform vec3 ripple = vec3(0.0, 0.0, 1.4);

uniform vec4 shallows : source_color = vec4(0.46, 0.86, 0.78, 1.0);
uniform vec4 tidal_water : source_color = vec4(0.16, 0.66, 0.65, 1.0);
uniform vec4 deep_water : source_color = vec4(0.082, 0.44, 0.57, 1.0);
uniform vec4 reflected_light : source_color = vec4(0.79, 0.98, 0.90, 1.0);


vec3 sample_seabed(vec2 position) {
	vec3 sand = mix(vec3(0.79, 0.73, 0.61), texture(seabed, position / 57.0).rgb, 0.58);
	vec2 grid = position / vec2(37.0, 29.0);
	vec2 tile = floor(grid);
	vec3 seeds = vec3(dot(tile, vec2(41.3, 93.1)), dot(tile, vec2(13.7, 76.4)), dot(tile, vec2(85.9, 23.3)));
	vec3 variation = fract(sin(seeds) * 7845.73);
	vec2 stone_position = fract(grid) - mix(vec2(0.25), vec2(0.75), variation.xy);
	float profile = length(stone_position * vec2(1.0, 1.32)) + 0.018 * sin(stone_position.x * 72.0);
	float radius = 0.11 + variation.y * 0.1;
	float stone = step(0.69, variation.z) * (1.0 - smoothstep(radius * 0.79, radius, profile));
	float sunlit = 1.0 - smoothstep(-0.11, 0.065, stone_position.y + stone_position.x * 0.4);
	vec3 stone_color = mix(vec3(0.20, 0.30, 0.28), vec3(0.43, 0.52, 0.44), sunlit);
	return mix(sand, stone_color, stone);
}


void fragment() {
	// Read coverage without filtering so light and foam cannot cross a tile boundary.
	ivec2 mask_size = textureSize(TEXTURE, 0);
	ivec2 texel = clamp(ivec2(UV * vec2(mask_size)), ivec2(0), mask_size - 1);
	if (texelFetch(TEXTURE, texel, 0).r == 0.0) {
		discard;
	}

	// Snap in map space so the pixels stay anchored when the camera moves or zooms.
	vec2 p = floor(UV * map_pixel_size * 0.5) * 2.0 + 1.0;
	float shore = max(0.0, (texture(TEXTURE, p / map_pixel_size).r * 255.0 - 1.0) / 254.0) * shallow_distance;
	float depth = smoothstep(29.0, shallow_distance, shore);
	float time = TIME;

	vec2 drift = vec2(
		sin(p.y * 0.092 + p.x * 0.031 - time * 0.77),
		cos(p.x * 0.071 - p.y * 0.082 + time * 0.64));
	vec2 bed_pos = p + drift * 0.92;
	vec3 water_color = mix(shallows.rgb, tidal_water.rgb, smoothstep(5.0, 41.0, shore));
	water_color = mix(water_color, deep_water.rgb, depth);
	float bed_visibility = 0.72 * (1.0 - smoothstep(13.0, shallow_distance, shore));
	if (bed_visibility > 0.0) {
		vec3 bed_tint = mix(vec3(1.0), vec3(0.59, 0.94, 1.04), smoothstep(5.0, 72.0, shore));
		water_color = mix(water_color, sample_seabed(bed_pos) * bed_tint, bed_visibility);
	}

	// Keep the soft moving light strongest on the visible seabed.
	vec2 light_pos = (p + drift * 2.5) * vec2(0.117, 0.153);
	float light_x = sin(light_pos.x + sin(light_pos.y * 0.75 - time * 0.42) + time * 0.56);
	float light_y = cos(light_pos.y - light_pos.x * 0.58 + 0.85 * sin(light_pos.x * 0.62 + time * 0.39));
	float lace = 1.0 - smoothstep(0.05, 0.33, abs(light_x + light_y * 0.64));
	float scattered_light = 0.65 + 0.35 * sin(p.x * 0.13 + p.y * 0.067 + time * 0.42);
	float light_on_bed = lace * scattered_light * smoothstep(2.0, 12.0, shore)
		* (1.0 - smoothstep(32.0, 77.0, shore));
	water_color = mix(water_color, reflected_light.rgb, 0.17 * light_on_bed);

	float swell = sin(p.x * 0.026 + p.y * 0.064 - time * 0.57)
		* cos(p.x * 0.041 - p.y * 0.035 + time * 0.39);
	water_color += vec3(0.007, 0.012, 0.011) * swell;

	float wash = 3.5 + 1.35 * sin(time * 0.82 + p.x * 0.065 - p.y * 0.082);
	float crest = 1.0 - smoothstep(0.45, 2.05, abs(shore - wash));
	float breaks = smoothstep(-0.31, 0.68, sin(p.x * 0.14 + p.y * 0.17 + time * 0.41));
	water_color = mix(water_color, reflected_light.rgb, crest * breaks * 0.23);

	if (ripple.z < 1.4) {
		float d = length((p - ripple.xy) * vec2(1.0, 1.24));
		float ring = 1.0 - smoothstep(0.5, 2.25, abs(d - ripple.z * 25.0));
		float fade = 1.0 - ripple.z / 1.4;
		water_color = mix(water_color, reflected_light.rgb, 0.32 * ring * fade * fade);
	}
	COLOR = vec4(water_color, 1.0);
}
