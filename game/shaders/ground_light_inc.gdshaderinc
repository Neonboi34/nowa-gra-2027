#include "res://shaders/pool_projection.gdshaderinc"

varying flat vec4 receiver_x;
varying flat vec4 receiver_y;
varying flat vec4 receiver_z;

vec3 ground_light_local(vec4 p) {
	return vec3(dot(receiver_x, p), dot(receiver_y, p), dot(receiver_z, p));
}

