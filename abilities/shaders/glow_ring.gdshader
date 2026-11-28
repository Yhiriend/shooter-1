// Anillo luminoso en el suelo que late (aura de Ojos nocturnos). Plano de 2 x 2.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(0.72, 0.5, 1.0, 1.0);
uniform float fade = 1.0;
uniform float pulse_speed = 2.5;

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

void fragment() {
	float r = length(local);
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);
	float band = smoothstep(0.55, 0.8, r) * smoothstep(1.0, 0.82, r);
	float inner = smoothstep(0.9, 0.0, r) * 0.25;
	float a = (band * (0.6 + pulse * 0.4) + inner * pulse) * fade;
	// Mezcla normal (no aditiva): sobre suelos claros lo aditivo casi no se ve.
	ALBEDO = mix(color.rgb, vec3(1.0), band * pulse * 0.35);
	ALPHA = clamp(a, 0.0, 1.0);
}
