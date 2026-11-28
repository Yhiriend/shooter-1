// Nube de humo (Nube de bambú y Siesta del bosque): una sola esfera.
// Su superficie se abulta y se mueve despacio con ruido y el borde es suave.
// Luz falsa (más clara arriba) y sin sombreado real: barata en móvil.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.85, 0.95, 0.85, 1.0);
uniform float alpha = 0.9;
// Multiplicador para desvanecer al final (1 = normal, 0 = invisible).
uniform float fade = 1.0;
// Cuánto se abulta la superficie, en metros.
uniform float puff = 0.25;
uniform float speed = 0.35;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 dir = normalize(VERTEX);
	float n = noise(dir * 2.2 + vec3(0.0, TIME * speed, TIME * speed * 0.6));
	VERTEX += NORMAL * (n - 0.35) * puff;
}

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float light = 0.82 + 0.18 * clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb * light + vec3(rim * 0.08);
	ALPHA = alpha * fade * (1.0 - pow(rim, 3.0) * 0.7);
}
