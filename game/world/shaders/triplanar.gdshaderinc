// Texture coordinates for cliffs and rocks without UV unwrapping: the texture is projected
// from whichever side the surface faces most. Up-facing surfaces use the ground plan,
// walls use their side view with the texture's top edge pointing up.
vec2 triplanar_uv(vec3 position, vec3 normal) {
	vec3 facing = abs(normal);
	if (facing.y > facing.x && facing.y > facing.z) {
		return position.xz;
	}
	return facing.x > facing.z ? vec2(position.z, -position.y) : vec2(position.x, -position.y);
}
