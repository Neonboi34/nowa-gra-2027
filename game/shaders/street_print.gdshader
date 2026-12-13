shader_type spatial;

global uniform float night;
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 cell_size;
uniform float illumination = 0.0;
instance uniform int plate_variant = -1;

varying flat float variant;

void vertex() {
	variant = plate_variant >= 0 ? float(plate_variant) : min(7.0, floor(COLOR.a * 8.0));
}

void fragment() {
	vec3 ink = COLOR.rgb;
	if (UV.x > 0.0) {
		vec2 pixel = mix(vec2(0.5), cell_size - vec2(0.5), vec2((UV.x - 0.125) / 0.875, UV.y));
		vec2 atlas_uv = (pixel + vec2(0.0, variant * cell_size.y)) / (cell_size * vec2(1.0, 8.0));
		ink *= texture(artwork, atlas_uv).rgb;
		EMISSION = ink * smoothstep(0.25, 0.6, night) * illumination;
	}
	ALBEDO = ink;
	ROUGHNESS = 0.85;
}
