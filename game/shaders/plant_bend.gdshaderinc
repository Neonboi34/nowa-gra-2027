global uniform sampler2D plant_discs : filter_nearest, repeat_disable;
global uniform int plant_disc_count;
global uniform vec4 plant_disc_bounds;

vec3 plant_bend(vec3 world_pos, float height, float compression) {
	if (plant_disc_count == 0 || height <= 0.0 ||
		any(lessThan(world_pos.xz, plant_disc_bounds.xy)) ||
		any(greaterThan(world_pos.xz, plant_disc_bounds.zw))) {
		return vec3(0.0);
	}
	float pressure = 0.0;
	vec2 away = vec2(0.0);
	for (int i = 0; i < plant_disc_count; i++) {
		vec4 disc = texelFetch(plant_discs, ivec2(i, 0), 0);
		vec2 offset = world_pos.xz - disc.xy;
		float dist_sq = dot(offset, offset);
		if (dist_sq < disc.z * disc.z) {
			float dist = sqrt(dist_sq);
			float amount = disc.w * (1.0 - smoothstep(max(disc.z - 0.65, disc.z * 0.4), disc.z, dist));
			if (amount > pressure) {
				pressure = amount;
				away = offset / max(dist, 0.15);
			}
		}
	}
	away *= min(height, 0.65) * pressure * 0.55;
	return vec3(away.x, -height * compression * pressure, away.y);
}
