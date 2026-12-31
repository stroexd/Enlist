// A small path tracer for the icon: brass, leather, wax and paper as distance fields under a soft box light.
// Build: gcc -O3 -march=native -ffast-math -fopenmp render.c -o render -lm
// Usage: render size samples sheet.rgb sheetsize wood.rgb woodsize out.ppm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } V;
static V v(float x, float y, float z) { V r = { x, y, z }; return r; }
static V add(V a, V b) { return v(a.x + b.x, a.y + b.y, a.z + b.z); }
static V sub(V a, V b) { return v(a.x - b.x, a.y - b.y, a.z - b.z); }
static V mul(V a, float s) { return v(a.x * s, a.y * s, a.z * s); }
static V had(V a, V b) { return v(a.x * b.x, a.y * b.y, a.z * b.z); }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V cross(V a, V b) { return v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }
static V norm(V a) { return mul(a, 1.0f / sqrtf(dot(a, a))); }
static float mixf(float a, float b, float t) { return a + (b - a) * t; }
static V mix(V a, V b, float t) { return add(mul(a, 1 - t), mul(b, t)); }
static float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static float sstep(float a, float b, float x) { float t = clampf((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); }

typedef struct { unsigned long long s; } Rng;
static float rnd(Rng *r) {
	r->s ^= r->s << 13; r->s ^= r->s >> 7; r->s ^= r->s << 17;
	return (float)((r->s >> 40) / 16777216.0);
}

static float *sheet, *wood;
static int sheetSize, woodSize;
static V sample(const float *image, int size, int channels, float u, float w, float *alpha) {
	u = clampf(u, 0, 0.9999f) * (size - 1); w = clampf(w, 0, 0.9999f) * (size - 1);
	int x = (int)u, y = (int)w; float fx = u - x, fy = w - y, c[4] = { 0, 0, 0, 1 };
	for (int i = 0; i < channels; i++) {
		float a = image[(y * size + x) * channels + i], b = image[(y * size + x + 1) * channels + i];
		float d = image[((y + 1) * size + x) * channels + i], e = image[((y + 1) * size + x + 1) * channels + i];
		c[i] = mixf(mixf(a, b, fx), mixf(d, e, fx), fy);
	}
	if (alpha) *alpha = c[3];
	return v(c[0], c[1], c[2]);
}

enum { WOOD, SHEET, BRASS, LEATHER, WAX, GLASS, DARK };

// The spyglass is a lathe shape: (x along the tube, r away from its axis).
static float box2(float x, float r, float x0, float x1, float radius, float round) {
	float cx = (x0 + x1) / 2, hx = (x1 - x0) / 2 - round;
	float dx = fabsf(x - cx) - hx, dr = r - (radius - round);
	float ox = dx > 0 ? dx : 0, orr = dr > 0 ? dr : 0;
	float in = dx > dr ? dx : dr;
	return sqrtf(ox * ox + orr * orr) + (in < 0 ? in : 0) - round;
}

static const float AXIS = 0.50f; // turn of the spyglass on the table
static V glassOrigin = { 0.035f, -0.12f, 0.262f };

static float spyglass(V p, int *material) {
	V q = sub(p, glassOrigin);
	float c = cosf(AXIS), s = sinf(AXIS);
	float x = q.x * c + q.y * s, y = -q.x * s + q.y * c, r = sqrtf(y * y + q.z * q.z);
	float best = 1e9f, d;
	#define PART(x0, x1, radius, round, m) d = box2(x, r, x0, x1, radius, round); if (d < best) { best = d; *material = m; }
	PART(-1.13f, -1.06f, 0.128f, 0.020f, BRASS)
	PART(-1.09f, -0.98f, 0.098f, 0.015f, BRASS)
	PART(-1.00f, -0.52f, 0.108f, 0.006f, BRASS)
	PART(-0.60f, -0.555f, 0.136f, 0.014f, BRASS)
	PART(-0.555f, -0.50f, 0.150f, 0.018f, BRASS)
	PART(-0.52f, 0.00f, 0.140f, 0.006f, BRASS)
	PART(-0.075f, -0.03f, 0.170f, 0.014f, BRASS)
	PART(-0.03f, 0.045f, 0.188f, 0.022f, BRASS)
	PART(0.02f, 0.86f, 0.172f, 0.008f, LEATHER)
	PART(0.10f, 0.125f, 0.182f, 0.010f, BRASS)
	PART(0.80f, 0.84f, 0.186f, 0.014f, BRASS)
	PART(0.84f, 1.06f, 0.200f, 0.012f, BRASS)
	PART(1.00f, 1.10f, 0.222f, 0.024f, BRASS)
	// Hollow the front and set the lens into it.
	float bore = box2(x, r, 1.035f, 1.4f, 0.176f, 0.01f);
	if (-bore > best) { best = -bore; *material = DARK; }
	float bulge = sqrtf((x - 0.62f) * (x - 0.62f) + r * r) - 0.455f, rim = r - 0.176f, back = 1.0f - x;
	d = bulge > rim ? bulge : rim; if (back > d) d = back;
	if (d < best) { best = d; *material = GLASS; }
	return best;
}

static const float SHEET_TURN = -0.13f;
static void toSheet(float x, float y, float *u, float *w) {
	float c = cosf(SHEET_TURN), s = sinf(SHEET_TURN);
	*u = x * c + y * s; *w = -x * s + y * c;
}
static float sheetHeight(float u, float w) {
	float lift = sstep(0.62f, 1.25f, (u * 0.8f + w * 0.9f)) * 0.0f;
	float corner = clampf(u * 0.72f - w * 0.70f - 0.80f, 0, 1);
	float corner2 = clampf(-u * 0.72f + w * 0.70f - 0.86f, 0, 1);
	return 0.03f + 0.010f * sinf(u * 4.1f + 1.0f) * sinf(w * 3.2f) + corner * corner * 0.9f + corner2 * corner2 * 1.3f + lift;
}
#define SHEET_U 0.86f
#define SHEET_W 1.06f

static V sealAt = { 0.47f, -0.58f, 0 };
static float star(float x, float y, float r, float inner) {
	float an = (float)M_PI / 5, en = (float)M_PI / 5 * 2;
	float a = atan2f(x, y), bn = fmodf(fabsf(a) + 20 * an, 2 * an) - an, l = sqrtf(x * x + y * y);
	(void)en;
	float px = l * cosf(bn), py = l * fabsf(sinf(bn));
	float ax = r, ay = 0, bx = inner * cosf(an), by = inner * sinf(an);
	float ex = bx - ax, ey = by - ay, wx = px - ax, wy = py - ay;
	float t = clampf((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1);
	float dx = wx - ex * t, dy = wy - ey * t, d = sqrtf(dx * dx + dy * dy);
	return ex * wy - ey * wx > 0 ? -d : d;
}
static float seal(V p) {
	float x = p.x - sealAt.x, y = p.y - sealAt.y, u, w;
	toSheet(p.x, p.y, &u, &w);
	float z = p.z - sheetHeight(u, w), r = sqrtf(x * x + y * y), a = atan2f(y, x);
	float edge = 0.262f + 0.018f * sinf(a * 5 + 1.2f) + 0.012f * sinf(a * 8 + 0.3f);
	float height = 0.050f;
	float dr = r - edge + 0.035f, dz = fabsf(z) - height + 0.035f;
	float ox = dr > 0 ? dr : 0, oz = dz > 0 ? dz : 0, in = dr > dz ? dr : dz;
	float body = sqrtf(ox * ox + oz * oz) + (in < 0 ? in : 0) - 0.035f;
	float ca = cosf(0.25f), sa = sinf(0.25f);
	float dish = sstep(0.196f, 0.176f, r) * 0.024f;
	float mark = sstep(0.010f, -0.010f, star(x * ca + y * sa, -x * sa + y * ca, 0.158f, 0.068f)) * 0.026f;
	return (body + dish - mark) * 0.8f;
}

static float scene(V p, int *material) {
	int m = BRASS;
	float best = p.z, d; *material = WOOD;
	float u, w; toSheet(p.x, p.y, &u, &w);
	if (p.z < 0.75f) {
		float h = sheetHeight(u, w), du = fabsf(u) - SHEET_U, dw = fabsf(w) - SHEET_W;
		float ragged = 0.010f * sinf(u * 23 + 3 * sinf(w * 7)) + 0.008f * sinf(w * 31 + 2 * sinf(u * 9));
		float side = (du > dw ? du : dw) + ragged, slab = fabsf(p.z - h) - 0.006f;
		d = (side > slab ? side : slab) * 0.62f;
		if (d < best) { best = d; *material = SHEET; }
		float around = sqrtf((p.x - sealAt.x) * (p.x - sealAt.x) + (p.y - sealAt.y) * (p.y - sealAt.y)) - 0.34f;
		if (around < best) { d = seal(p); if (d < best) { best = d; *material = WAX; } }
	}
	d = spyglass(p, &m);
	if (d < best) { best = d; *material = m; }
	return best;
}

static V normal(V p) {
	int m; float e = 0.0009f;
	float a = scene(v(p.x + e, p.y - e, p.z - e), &m), b = scene(v(p.x - e, p.y - e, p.z + e), &m);
	float c = scene(v(p.x - e, p.y + e, p.z - e), &m), d = scene(v(p.x + e, p.y + e, p.z + e), &m);
	return norm(v(a - b - c + d, -a - b + c + d, -a + b - c + d));
}

static V sky(V d) {
	V base = mix(v(0.10f, 0.085f, 0.075f), v(0.34f, 0.36f, 0.42f), sstep(-0.1f, 1.0f, d.z));
	V key = norm(v(-0.62f, 0.52f, 0.72f));
	float k = dot(d, key);
	base = add(base, mul(v(1.0f, 0.86f, 0.66f), 11.0f * sstep(0.895f, 0.935f, k)));
	V strip = norm(v(0.80f, -0.35f, 0.42f));
	base = add(base, mul(v(0.55f, 0.72f, 1.0f), 2.4f * sstep(0.88f, 0.93f, dot(d, strip))));
	base = add(base, mul(v(1.0f, 0.55f, 0.25f), 0.55f * sstep(0.1f, -0.2f, d.z)));
	return base;
}

static V cosine(V n, Rng *r) {
	float a = 6.2831853f * rnd(r), z = 2 * rnd(r) - 1, s = sqrtf(1 - z * z);
	return norm(add(n, mul(v(s * cosf(a), s * sinf(a), z), 0.999f)));
}
static V reflect(V d, V n) { return sub(d, mul(n, 2 * dot(d, n))); }
static float hash(float x, float y) { float h = sinf(x * 127.1f + y * 311.7f) * 43758.5453f; return h - floorf(h); }
static float vnoise(float x, float y) {
	float ix = floorf(x), iy = floorf(y), fx = x - ix, fy = y - iy;
	fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
	return mixf(mixf(hash(ix, iy), hash(ix + 1, iy), fx), mixf(hash(ix, iy + 1), hash(ix + 1, iy + 1), fx), fy);
}

static V trace(V o, V d, Rng *r) {
	V light = v(0, 0, 0), through = v(1, 1, 1);
	for (int bounce = 0; bounce < 5; bounce++) {
		float t = 0.002f; int m = WOOD, hit = 0;
		for (int i = 0; i < 170 && t < 14; i++) {
			float s = scene(add(o, mul(d, t)), &m);
			if (s < 0.0004f) { hit = 1; break; }
			t += s;
		}
		if (!hit) return add(light, had(through, sky(d)));
		V p = add(o, mul(d, t)), n = normal(p), albedo = v(0.5f, 0.5f, 0.5f);
		if (dot(n, d) > 0) n = mul(n, -1);
		float rough = 1, spec = 0; int metal = 0;
		V q = sub(p, glassOrigin);
		float along = q.x * cosf(AXIS) + q.y * sinf(AXIS), side = -q.x * sinf(AXIS) + q.y * cosf(AXIS);
		float around = atan2f(q.z, side);
		if (m == WOOD) {
			albedo = sample(wood, woodSize, 3, p.x * 0.27f + 0.5f, 0.5f - p.y * 0.27f, 0); spec = 0.03f; rough = 0.5f;
		} else if (m == SHEET) {
			float u, w; toSheet(p.x, p.y, &u, &w);
			albedo = sample(sheet, sheetSize, 3, u / SHEET_U * 0.5f + 0.5f, 0.5f - w / SHEET_W * 0.5f, 0);
		} else if (m == BRASS) {
			float wear = vnoise(along * 9 + 3, around * 2.5f) * 0.6f + vnoise(along * 34, around * 9) * 0.4f;
			albedo = mix(v(0.93f, 0.66f, 0.27f), v(0.62f, 0.38f, 0.13f), sstep(0.40f, 0.85f, wear));
			rough = mixf(0.16f, 0.42f, sstep(0.35f, 0.8f, wear)); metal = 1;
		} else if (m == LEATHER) {
			float g = vnoise(along * 60, around * 22) * 0.6f + vnoise(along * 130, around * 48) * 0.4f;
			float wrap = fabsf(fmodf(along * 7 + around / 6.2831853f + 10, 1) - 0.5f) * 2;
			albedo = mul(mix(v(0.012f, 0.028f, 0.056f), v(0.034f, 0.070f, 0.120f), g), mixf(0.30f, 1, sstep(0.0f, 0.10f, wrap)));
			float worn = sstep(0.62f, 0.85f, vnoise(along * 11 + 2, around * 3.1f) * 0.65f + g * 0.35f);
			albedo = mix(albedo, v(0.23f, 0.13f, 0.07f), worn * 0.8f);
			V bump = v(vnoise(along * 60 + 5, around * 22) - 0.5f, vnoise(along * 60, around * 22 + 9) - 0.5f, 0);
			n = norm(add(n, mul(bump, 0.35f))); spec = 0.05f; rough = 0.42f;
		} else if (m == WAX) {
			albedo = v(0.46f, 0.014f, 0.012f); spec = 0.05f; rough = 0.30f;
		} else if (m == GLASS) {
			albedo = v(0.02f, 0.05f, 0.08f); spec = 0.08f; rough = 0.03f;
		} else albedo = v(0.03f, 0.022f, 0.015f);

		float cosi = -dot(d, n), fresnel = powf(1 - clampf(cosi, 0, 1), 5);
		V out;
		if (metal) {
			out = norm(add(reflect(d, n), mul(cosine(n, r), rough * rough * 1.6f)));
			if (dot(out, n) <= 0) out = cosine(n, r);
			through = had(through, add(albedo, mul(sub(v(1, 1, 1), albedo), fresnel)));
		} else {
			float chance = spec > 0 ? spec + (1 - spec) * fresnel : 0;
			if (rnd(r) < chance) {
				out = norm(add(reflect(d, n), mul(cosine(n, r), rough * rough * 1.6f)));
				if (dot(out, n) <= 0) out = cosine(n, r);
			} else { out = cosine(n, r); through = had(through, albedo); }
		}
		o = add(p, mul(n, 0.003f)); d = out;
	}
	return light;
}

static float *load(const char *path, int size, int channels) {
	float *data = malloc(sizeof(float) * size * size * channels);
	FILE *f = fopen(path, "rb");
	if (!f || fread(data, sizeof(float), size * size * channels, f) != (size_t)(size * size * channels)) { fprintf(stderr, "%s\n", path); exit(1); }
	fclose(f);
	return data;
}

int main(int argc, char **argv) {
	if (argc < 8) return 1;
	int size = atoi(argv[1]), samples = atoi(argv[2]);
	sheetSize = atoi(argv[4]); sheet = load(argv[3], sheetSize, 3);
	woodSize = atoi(argv[6]); wood = load(argv[5], woodSize, 3);
	float tx = argc > 9 ? atof(argv[9]) : 0.0f, ty = argc > 10 ? atof(argv[10]) : -0.02f;
	V target = v(tx, ty, 0.08f), eye = v(tx, ty - 3.08f, 7.4f);
	V f = norm(sub(target, eye)), right = norm(cross(f, v(0, 1, 0))), up = cross(right, f);
	float zoom = argc > 8 ? atof(argv[8]) : 0.1395f;
	float *image = calloc(size * size * 3, sizeof(float));
	#pragma omp parallel for schedule(dynamic, 4)
	for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) {
		Rng r = { (unsigned long long)(y * 7919 + x) * 2654435761ULL + 88172645463325252ULL };
		for (int i = 0; i < 8; i++) rnd(&r);
		V sum = v(0, 0, 0);
		for (int s = 0; s < samples; s++) {
			float px = ((x + rnd(&r)) / size * 2 - 1) * zoom, py = (1 - (y + rnd(&r)) / size * 2) * zoom;
			V c = trace(eye, norm(add(f, add(mul(right, px), mul(up, py)))), &r);
			float top = c.x > c.y ? c.x : c.y; if (c.z > top) top = c.z;
			if (top > 5) c = mul(c, 5 / top);
			sum = add(sum, c);
		}
		image[(y * size + x) * 3] = sum.x / samples; image[(y * size + x) * 3 + 1] = sum.y / samples; image[(y * size + x) * 3 + 2] = sum.z / samples;
	}
	FILE *out = fopen(argv[7], "wb");
	fwrite(image, sizeof(float), size * size * 3, out);
	fclose(out);
	return 0;
}
