shader_type canvas_item;
// Dirt layer: stony soil where the density mask is solid, dark tunnel where dug.

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 grid = vec2(91.0, 161.0);   // mask texels (grid corners)
uniform vec2 world = vec2(720.0, 1280.0);
uniform float cell = 8.0;
uniform vec3 soil_a : source_color = vec3(0.70, 0.45, 0.27);
uniform vec3 soil_b : source_color = vec3(0.56, 0.34, 0.19);
uniform vec3 tunnel : source_color = vec3(0.24, 0.13, 0.08);
uniform vec3 rock_a : source_color = vec3(0.47, 0.47, 0.52);
uniform vec3 rock_b : source_color = vec3(0.33, 0.33, 0.38);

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

// x = distance to nearest stone center, y = to second nearest, z = stone id.
vec3 stones(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash(i + g), hash(i + g + vec2(17.3, 5.1)));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash(i + g + vec2(3.7, 9.2));
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2), id);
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

	vec3 st = stones(px / 85.0);
	vec3 soil = mix(soil_a, soil_b, st.z * 0.7 + fbm(px / 60.0) * 0.3);
	soil *= 0.92 + 0.16 * fbm(px / 14.0);
	soil = mix(soil * 0.86, soil, smoothstep(0.02, 0.08, st.y - st.x));  // cracks
	soil *= 1.0 + 0.18 * (1.0 - smoothstep(0.5, 0.9, m));                // lit rim

	vec3 hole = tunnel * (0.85 + 0.3 * fbm(px / 40.0));
	hole *= 1.0 - 0.3 * smoothstep(0.4, 0.6, solid_at(px - vec2(0.0, 7.0)));  // overhang shade
	hole *= mix(0.7, 1.0, 1.0 - smoothstep(0.05, 0.5, m));                    // edge darkening

	// Bedrock: cool grey cobbles with dark mortar, outlined, slight bevel.
	float hm = hard_at(px);
	float haa = max(fwidth(hm), 0.02);
	float hard = smoothstep(0.5 - haa, 0.5 + haa, hm);
	vec3 cob = stones(px / 26.0);
	vec3 rock = mix(rock_a, rock_b, cob.z) * (0.9 + 0.2 * fbm(px / 10.0));
	rock = mix(vec3(0.16, 0.15, 0.18), rock, smoothstep(0.03, 0.1, cob.y - cob.x));
	rock *= 1.0 + 0.25 * (1.0 - smoothstep(0.5, 0.75, hard_at(px + vec2(0.0, -5.0))));
	float rim = smoothstep(0.5 - haa, 0.5 + haa, hm) - smoothstep(0.62, 0.72, hm);
	rock = mix(rock, vec3(0.13, 0.08, 0.06), clamp(rim, 0.0, 1.0) * 0.9);

	vec3 col = mix(hole, soil, solid);
	COLOR = vec4(mix(col, rock, hard), 1.0);
}
