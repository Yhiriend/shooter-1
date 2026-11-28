// Charco o poza en el suelo sobre un plano: miel (remolinos y burbujas que revientan)
// o agua termal (ondas). El borde también se dibuja aquí: miel espesa o piedras.
// Todo en una sola malla, sin partículas.
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

uniform vec4 liquid : source_color = vec4(1.0, 0.7, 0.18, 1.0);
uniform vec4 rim_color : source_color = vec4(0.8, 0.5, 0.1, 1.0);
uniform float alpha = 0.85;
uniform float fade = 1.0;
// 1 = burbujas de miel; 0 = ninguna.
uniform float bubbles = 1.0;
// 1 = ondas de agua; 0 = ninguna.
uniform float ripples = 0.0;
// 1 = el borde son piedras sueltas; 0 = borde liso.
uniform float stones = 0.0;
uniform float roughness_value = 0.15;

varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	// El plano mide 2 x 2 en unidades locales: local va de -1 a 1.
	local = VERTEX.xz;
}

void fragment() {
	float r = length(local);
	if (r > 1.0) {
		discard;
	}
	// Remolino lento del líquido.
	float swirl = noise(local * 3.0 + vec2(TIME * 0.15, -TIME * 0.1)) * 0.6
		+ noise(local * 7.0 - vec2(TIME * 0.2, TIME * 0.12)) * 0.4;
	vec3 color = liquid.rgb * (0.86 + swirl * 0.26);

	// Burbujas: una por celda, con su ritmo; crecen y revientan en un aro claro.
	if (bubbles > 0.0) {
		vec2 grid = local * 4.5;
		vec2 cell = floor(grid);
		float seed = hash(cell);
		vec2 center = cell + 0.25 + 0.5 * vec2(hash(cell + 3.1), hash(cell + 7.7));
		float phase = fract(TIME * (0.25 + seed * 0.35) + seed);
		float size = phase * 0.28;
		float d = length(grid - center);
		float ring = smoothstep(size, size - 0.05, d) * smoothstep(size - 0.12, size - 0.05, d);
		float dome = smoothstep(size, 0.0, d) * 0.35;
		color += vec3(ring * (1.0 - phase) * 0.5 + dome * step(phase, 0.85) * 0.25) * bubbles;
	}

	// Ondas de agua que salen del centro.
	if (ripples > 0.0) {
		float wave = sin(r * 22.0 - TIME * 3.0) * 0.5 + 0.5;
		color += vec3(pow(wave, 6.0) * 0.18 * (1.0 - r)) * ripples;
	}

	// Borde.
	float edge = smoothstep(0.84, 0.9, r);
	vec3 rim = rim_color.rgb;
	float rim_alpha = 1.0;
	if (stones > 0.0) {
		float angle = atan(local.y, local.x) / 6.2831853 + 0.5;
		float slot = angle * 22.0;
		float id = floor(slot);
		float within = fract(slot);
		float bump = smoothstep(0.0, 0.18, within) * smoothstep(1.0, 0.82, within);
		float radial = smoothstep(0.86, 0.9, r) * smoothstep(1.0, 0.95, r);
		rim *= 0.85 + hash(vec2(id, 1.0)) * 0.3;
		rim_alpha = bump * radial;
		edge *= rim_alpha;
	}
	color = mix(color, rim, edge);

	ALBEDO = color;
	ROUGHNESS = mix(roughness_value, 0.8, edge);
	SPECULAR = 0.7;
	ALPHA = mix(alpha, 1.0, edge) * fade * (1.0 - smoothstep(0.985, 1.0, r) * (1.0 - stones));
}
