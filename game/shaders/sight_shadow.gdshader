shader_type canvas_item;
render_mode world_vertex_coords, unshaded;

uniform vec2 eye_px;
uniform float on = 1.0;

void vertex() {
	vec2 to = VERTEX - eye_px;
	if (on < 0.5 || dot(UV, to) <= 0.0) {
		VERTEX = eye_px;
	} else if (COLOR.r > 0.5) {
		VERTEX += to * (100000.0 / max(length(to), 0.001));
	}
}

void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
}
