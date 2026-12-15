shader_type canvas_item;
// Dirt layer: stony soil where the density mask is solid, dark tunnel where dug.
// Surfaces sample seamless tiles rendered in Blender (art/blender/build_props.py).

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 grid = vec2(91.0, 161.0);   // mask texels (grid corners)
uniform vec2 world = vec2(720.0, 1280.0);
uniform float cell = 8.0;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tunnel_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile = 512.0;  // world px per texture repeat

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

float solid_at(vec2 px) {
	return texture(mask, (px / cell + 0.5) / grid).r;
}

float hard_at(vec2 px) {
	return texture(mask, (px / cell + 0.5) / grid).g;
}

void fragment() {
	vec2 px = UV * world;
	float m = solid_at(px);
	float aa = max(fwidth(m), 0.02);
	float solid = smoothstep(0.5 - aa, 0.5 + aa, m);

	// Large-scale tint breaks up visible tiling.
	float macro = fbm(px / 190.0);
	vec3 soil = texture(soil_tex, px / tile).rgb * (0.86 + 0.28 * macro);
	soil *= 1.0 + 0.18 * (1.0 - smoothstep(0.5, 0.9, m));                // lit rim

	vec3 hole = texture(tunnel_tex, px / tile + vec2(0.37, 0.61)).rgb * (0.85 + 0.3 * macro);
	hole *= 1.0 - 0.3 * smoothstep(0.4, 0.6, solid_at(px - vec2(0.0, 7.0)));  // overhang shade
	hole *= mix(0.7, 1.0, 1.0 - smoothstep(0.05, 0.5, m));                    // edge darkening

	// Bedrock: cobble tile, outlined, lit from above.
	float hm = hard_at(px);
	float haa = max(fwidth(hm), 0.02);
	float hard = smoothstep(0.5 - haa, 0.5 + haa, hm);
	vec3 rock = texture(rock_tex, px / (tile * 0.6)).rgb;
	rock *= 1.0 + 0.25 * (1.0 - smoothstep(0.5, 0.75, hard_at(px + vec2(0.0, -5.0))));
	float rim = smoothstep(0.5 - haa, 0.5 + haa, hm) - smoothstep(0.62, 0.72, hm);
	rock = mix(rock, vec3(0.13, 0.08, 0.06), clamp(rim, 0.0, 1.0) * 0.9);

	vec3 col = mix(hole, soil, solid);
	COLOR = vec4(mix(col, rock, hard), 1.0);
}
