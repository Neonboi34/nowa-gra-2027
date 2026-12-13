int window_random(ivec3 cell) {
	uint n = uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u ^ uint(cell.z) * 83492791u;
	n = ((n >> 16u) ^ n) * 73244475u;
	n = ((n >> 16u) ^ n) * 73244475u;
	return int(((n >> 16u) ^ n) % 100u);
}
