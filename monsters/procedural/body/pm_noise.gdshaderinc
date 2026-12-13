// Bruits 3D procéduraux partagés par les shaders des monstres procéduraux (peau, yeux).
// Évalués sur la position de repos : les motifs et le relief restent collés au corps qui bouge.

float pm_hash3(vec3 pin) {
	vec3 p = fract(pin * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 pm_hash33(vec3 pin) {
	vec3 p = fract(pin * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Bruit de valeur lissé, 0..1.
float pm_vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(pm_hash3(i), pm_hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(pm_hash3(i + vec3(0.0, 1.0, 0.0)), pm_hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(pm_hash3(i + vec3(0.0, 0.0, 1.0)), pm_hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(pm_hash3(i + vec3(0.0, 1.0, 1.0)), pm_hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// Somme fractale (octaves 1..6), environ 0..1, moyenne ~0,47.
float pm_fbm(vec3 pin, int octaves) {
	vec3 p = pin;
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) {
			break;
		}
		s += a * pm_vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

// Bruit cellulaire : distances au 1er et au 2e point le plus proche (écailles, pores, plaques).
vec2 pm_cells(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int k = -1; k <= 1; k++) {
				vec3 g = vec3(float(k), float(y), float(z));
				vec3 r = g + pm_hash33(i + g) - f;
				float d = dot(r, r);
				if (d < f1) {
					f2 = f1;
					f1 = d;
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	return sqrt(vec2(f1, f2));
}

// Atténuation d'une couche selon sa fréquence à l'écran (fw = variation de la position par pixel) :
// un motif plus fin que ~2 pixels s'efface au lieu de scintiller.
float pm_lod_fade(float freq, float fw) {
	return 1.0 - smoothstep(0.25, 0.6, fw * freq);
}

// Relief sans UV ni tangentes (« surface gradient », Mikkelsen 2010) : perturbe la normale N par
// la hauteur h (mêmes unités que pos), à partir des dérivées écran. Marche sur un maillage skinné.
vec3 pm_bump_normal(vec3 n, vec3 pos, float h) {
	vec3 dpx = dFdx(pos);
	vec3 dpy = dFdy(pos);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 bumped = abs(det) * n - grad;
	float len = length(bumped);
	return len > 1e-8 ? bumped / len : n;
}
