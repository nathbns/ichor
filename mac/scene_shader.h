// What the graphics card draws for each theme: see scene.m. It is text for Metal, so there can be no line that
// starts with a hash in here.
//
// Lengths are in points, `y` going down, as in the window. Colours are as the screen has them, and are mixed so.
SHADER(

struct Frame {
    float2 size;     // the picture
    float2 mouse;
    float2 push;     // how fast the mouse goes, in points a second
    float2 look;     // where the eye went, -1 to 1
    float2 shake;    // how the Mac is moved
    float scale;
    float time;
    float step;
    int cups;
    int kind;        // which theme, see scene.h
    float brim;      // how wide what is in it can get, in units
    float red;       // the colour of the eye
    float green;
    float blue;
};

struct Cup {
    float2 mid;
    float unit;      // half of its width, without the handle; half of the height of the bag
    float level;     // how full it is, 0 to 1
    float2 lean;     // how far what is in it went to one side, in units; where the eye looks
    float turn;      // where the handle points; how high the hook of the bag is
    float pours;     // how thick what falls into it is, 0 for nothing; how shut the eye is
    float some;      // 0 when it is empty
    float dish;      // 0 for a small one, that has nothing around it, 1 with what it stands on, 2 with all there is
};

struct Corner { float4 at [[position]]; float2 uv; };

vertex Corner whole(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    Corner c;
    c.at = float4(p * float2(2, -2) + float2(-1, 1), 0, 1);
    c.uv = p;
    return c;
}

static float3 rgb(uint c) { return float3((c >> 16) & 255, (c >> 8) & 255, c & 255) / 255.0; }

// --- What flows ---------------------------------------------------------------------------------
//
// What is in each cup, one layer each.

constexpr sampler fluid(filter::linear, address::clamp_to_zero);
constexpr sampler round_off(filter::linear, address::clamp_to_edge);
constant float2 WAY[4] = { float2(1, 0), float2(-1, 0), float2(0, 1), float2(0, -1) };

static bool in_cup(float2 uv) { float2 p = uv * 2.0 - 1.0; return dot(p, p) < 0.97; }

// How wide it is in its cup: less and less as it goes down.
static float wide_of(Cup c, constant Frame &f) { return f.brim * (0.30 + 0.66 * c.level) * c.some; }

// The foam at rest: all around.
static float crema(float2 p) { return smoothstep(0.905, 0.95, length(p)); }

// Where the mouse is on it, from -1 to 1, far away when it is not.
static float2 on_top(Cup c, constant Frame &f) { return ((f.mouse - c.mid) / c.unit - c.lean) / max(wide_of(c, f), 0.05); }

// Waves: how high the top is, and how fast that changes. Then how it flows.
kernel void cup_move(texture2d_array<float> wave [[texture(0)]], texture2d_array<float> vel [[texture(1)]],
                     texture2d_array<float, access::write> wave_out [[texture(2)]], texture2d_array<float, access::write> vel_out [[texture(3)]],
                     constant Frame &f [[buffer(0)]], constant Cup *cups [[buffer(1)]], constant float *knock [[buffer(2)]], uint3 id [[thread_position_in_grid]]) {
    Cup c = cups[id.z];
    float size = float(wave.get_width());
    float2 uv = (float2(id.xy) + 0.5) / size;
    float2 p = uv * 2.0 - 1.0;
    float e = 1.0 / size;
    float2 w = wave.sample(fluid, uv, id.z).xy;
    float sum = 0.0;
    // Against the glass, a wave comes back.
    for (int k = 0; k < 4; k++) { float2 o = uv + WAY[k] * e; sum += in_cup(o) ? wave.sample(fluid, o, id.z).x : w.x; }
    float2 m = on_top(c, f);
    float2 mv = f.push / (c.unit * max(wide_of(c, f), 0.05));
    float speed = length(f.push);
    float2 d = p - m;
    float touch = exp(-dot(d, d) * 26.0) * step(length(m), 1.25);
    w.y += (sum * 0.25 - w.x) * 0.92;
    w.y += touch * clamp(speed / 900.0, 0.0, 1.0) * 0.016 * sin(f.time * 31.0);
    // What falls into it, and a knock on the Mac.
    w.y -= (exp(-dot(p, p) * 60.0) - 0.0167) * c.pours * 0.022 * (0.6 + 0.4 * sin(f.time * 47.0));
    float edge = length(p);
    w.y += *knock * smoothstep(0.55, 1.0, edge) * (0.6 + 0.4 * sin(atan2(p.y, p.x) * 3.0 + f.time * 13.0));
    w.y *= 0.982;
    w.x = (w.x + w.y) * 0.988;
    if (!in_cup(uv)) w = float2(0);
    wave_out.write(float4(clamp(w, -0.11, 0.11), 0, 0), id.xy, id.z);

    float2 v = vel.sample(fluid, uv, id.z).xy;
    float2 from = uv - v * f.step * 0.5;
    v = vel.sample(fluid, from, id.z).xy;
    v = mix(v, clamp(mv, -9.0, 9.0), touch * clamp(speed / 220.0, 0.0, 0.7));
    // It leans: what is on it goes along. What falls pushes it aside.
    v += c.lean * -2.4 * f.step * (1.0 - edge * edge);
    v += p * exp(-dot(p, p) * 9.0) * c.pours * 6.0 * f.step;
    v *= 1.0 - 0.75 * f.step;
    v *= smoothstep(1.0, 0.86, edge);
    vel_out.write(float4(v, 0, 0), id.xy, id.z);
}

// The foam goes with it. Once it is left alone, it goes back to the edge.
kernel void cup_skin(texture2d_array<float> skin [[texture(0)]], texture2d_array<float> vel [[texture(1)]], texture2d_array<float, access::write> skin_out [[texture(2)]],
                     constant Frame &f [[buffer(0)]], constant Cup *cups [[buffer(1)]], uint3 id [[thread_position_in_grid]]) {
    Cup c = cups[id.z];
    float2 uv = (float2(id.xy) + 0.5) / float(skin.get_width());
    float2 p = uv * 2.0 - 1.0;
    float2 v = vel.sample(fluid, uv, id.z).xy;
    float2 from = uv - v * f.step * 0.5;
    float now = skin.sample(fluid, from, id.z).x;
    float still = 1.0 - smoothstep(0.05, 0.6, length(v));
    now += (crema(p) - now) * f.step * (0.1 + 0.5 * still) * (1.0 - 0.9 * min(c.pours * 2.0, 1.0));
    skin_out.write(float4(now, 0, 0, 0), id.xy, id.z);
}

kernel void cup_gap(texture2d_array<float> vel [[texture(0)]], texture2d_array<float, access::write> gap [[texture(1)]], uint3 id [[thread_position_in_grid]]) {
    int2 i = int2(id.xy);
    int most = int(vel.get_width()) - 1;
    float x = vel.read(uint2(min(i + int2(1, 0), most)), id.z).x - vel.read(uint2(max(i - int2(1, 0), 0)), id.z).x;
    float y = vel.read(uint2(min(i + int2(0, 1), most)), id.z).y - vel.read(uint2(max(i - int2(0, 1), 0)), id.z).y;
    gap.write(float4((x + y) * 0.5), id.xy, id.z);
}

kernel void cup_press(texture2d_array<float> was [[texture(0)]], texture2d_array<float> gap [[texture(1)]], texture2d_array<float, access::write> now [[texture(2)]], uint3 id [[thread_position_in_grid]]) {
    int2 i = int2(id.xy);
    int most = int(was.get_width()) - 1;
    float size = float(was.get_width());
    float own = was.read(id.xy, id.z).x;
    float sum = 0.0;
    for (int k = 0; k < 4; k++) { int2 o = clamp(i + int2(WAY[k]), 0, most); sum += in_cup((float2(o) + 0.5) / size) ? was.read(uint2(o), id.z).x : own; }
    now.write(float4((sum - gap.read(id.xy, id.z).x) * 0.25), id.xy, id.z);
}

kernel void cup_even(texture2d_array<float> vel [[texture(0)]], texture2d_array<float> press [[texture(1)]], texture2d_array<float, access::write> now [[texture(2)]], uint3 id [[thread_position_in_grid]]) {
    int2 i = int2(id.xy);
    int most = int(vel.get_width()) - 1;
    float2 g = float2(press.read(uint2(min(i + int2(1, 0), most)), id.z).x - press.read(uint2(max(i - int2(1, 0), 0)), id.z).x, press.read(uint2(min(i + int2(0, 1), most)), id.z).x - press.read(uint2(max(i - int2(0, 1), 0)), id.z).x);
    now.write(float4(vel.read(id.xy, id.z).xy - g * 0.5, 0, 0), id.xy, id.z);
}

// --- Shapes -------------------------------------------------------------------------------------
//
// Drawn flat: each colour has an edge, and the light comes from the top left. Each answers how far its edge is, below 0
// within it.

constant float2 DARK = float2(0.16, 0.24);

static float2 turned(float2 q, float a) { return float2(q.x * cos(a) + q.y * sin(a), q.y * cos(a) - q.x * sin(a)); }

static float stick(float2 q, float2 a, float2 b, float r) {
    float2 d = b - a;
    return length(q - a - d * clamp(dot(q - a, d) / dot(d, d), 0.0, 1.0)) - r;
}

static float box(float2 q, float2 half_of, float r) {
    float2 d = abs(q) - half_of + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

static float chance(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

// Two shapes that melt into each other.
static float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

static float in(float far, float e) { return smoothstep(e, -e, far); }

static void over(thread float4 &c, float3 own, float k) { c = c * (1.0 - k) + float4(own * k, k); }

static void over(thread float4 &c, uint own, float k) { over(c, rgb(own), k); }

// --- Coffee -------------------------------------------------------------------------------------

enum Kind { COFFEE = 1, BLOOD, EYE };

// The cup and its handle, as one shape.
static float with_handle(float2 q, Cup c) { return min(length(q) - 1.0, stick(q, float2(0), 1.36 * float2(cos(c.turn), sin(c.turn)), 0.17)); }

static float4 cup_at(float2 q, Cup c, int which, constant Frame &f, texture2d_array<float> wave, texture2d_array<float> skin) {
    float4 out = float4(0);
    if (dot(q, q) > 3.6) return out;
    float e = 0.6 / (c.unit * f.scale);
    float r = length(q);
    if (c.dish > 0.5) {
        // Never thinner than what the screen can show.
        float thin = max(0.012, e * 0.8);
        over(out, float3(0), 0.45 * in(length(q - float2(0.10, 0.16)) - 1.54, e));
        float on = in(r - 1.54, e);
        over(out, 0xe9e2d6, on);
        over(out, 0xa4592a, in(abs(r - 1.47) - thin, e) * min(0.012 / thin + 0.25, 1.0));
        over(out, 0xd9d0c1, in(r - 1.12, e));
        over(out, 0xb9ad9b, on * in(with_handle(q - DARK, c), e));
    } else over(out, float3(0), 0.45 * in(with_handle(q - DARK * 0.6, c), e));
    // What is higher moves more when the eye does.
    float2 rim = f.look * -0.022 * min(c.dish, 1.0);
    q -= rim;
    over(out, 0xfbf7ef, in(with_handle(q, c), e));
    float inside = in(length(q) - 0.92, e);
    over(out, 0xd8cebf, inside);
    over(out, 0xefe8dc, inside * in(length(q - float2(0.13, 0.20)) - 0.92, e));
    if (c.some <= 0.0) return out;

    // Its edge goes with the waves.
    float wide = wide_of(c, f);
    if (c.dish < 0.5) wide *= 0.88 / f.brim;
    float2 m = (q + rim * (1.0 - c.level) - c.lean) / wide;
    float far = length(m);
    float2 way = m / max(far, 0.001);
    float edge = 1.0 + 0.55 * wave.sample(round_off, way * 0.42 + 0.5, which).x + 0.006 * sin(2.0 * atan2(m.y, m.x) + float(which));
    float ec = e / wide;
    float body = smoothstep(ec, -ec, far - edge) * inside;
    if (body <= 0.0) return out;
    float2 uv = m * min(1.0, 0.94 / max(far, 0.001)) * 0.5 + 0.5;
    // From four places around, so that its edges are smooth.
    float2 n = float2(2.6 / float(wave.get_width()), 0.0);
    float2 d = float2(n.x * 0.7, -n.x * 0.7);
    float a1 = wave.sample(round_off, uv + d.xx, which).x - wave.sample(round_off, uv - d.xx, which).x;
    float a2 = wave.sample(round_off, uv + d, which).x - wave.sample(round_off, uv - d, which).x;
    float2 slope = float2(wave.sample(round_off, uv + n, which).x - wave.sample(round_off, uv - n, which).x, wave.sample(round_off, uv + n.yx, which).x - wave.sample(round_off, uv - n.yx, which).x);
    slope = (slope + 0.7 * float2(a1 + a2, a1 - a2)) / 5.2;
    float3 own = rgb(0x2c140a);
    // One light, from the window. It breaks with the waves.
    float2 g = m + slope * 5.0 + f.look * 0.05 * min(c.dish, 1.0);
    float turn = clamp(atan2(-g.y, -g.x) - 0.873, -0.5, 0.5) + 0.873;
    float glint = in(length(g + 0.68 * float2(cos(turn), sin(turn))) - 0.062, ec + 0.004);
    own = mix(own, rgb(0x6b3a1e), glint);
    own = mix(own, rgb(0x4a2412), (1.0 - glint) * smoothstep(0.018, 0.024, dot(slope, float2(-0.55, -0.83))));
    // The foam: a line all around, and what the mouse pulled out of it.
    float s = 0.0;
    float2 o = float2(0.8 / float(skin.get_width()), 0.0);
    s += skin.sample(round_off, uv + o, which).x + skin.sample(round_off, uv - o, which).x + skin.sample(round_off, uv + o.yx, which).x + skin.sample(round_off, uv - o.yx, which).x;
    float line = max(0.055, 1.1 / (c.unit * wide));
    float foam = max(smoothstep(-ec, ec, far - edge + line), smoothstep(0.17, 0.21, s * 0.25));
    // What falls into it.
    foam = max(foam, in(length(m + 0.02 * float2(sin(f.time * 23.0), cos(f.time * 19.0))) - 0.13 * c.pours / max(wide, 0.3), ec) * step(0.01, c.pours));
    over(out, mix(own, rgb(0xb9733a), foam), body);
    return out;
}

// --- Blood --------------------------------------------------------------------------------------
//
// A bag of it, on its hook. In lengths of its own: from its middle, the pouch goes 0.64 aside and 0.86 up and down.

constexpr sampler print(filter::linear, mip_filter::linear, address::clamp_to_edge);

constant float FLOOR = 1.75;
constant float SPOUT = 1.03;
// Where blood ran down the bag, how far, and how thick. Then what comes down from above it.
constant float3 RUNS[8] = { float3(-0.555, 0.03, 0.062), float3(-0.40, -0.51, 0.045), float3(-0.27, -0.23, 0.040), float3(-0.05, -0.53, 0.036), float3(0.20, -0.07, 0.050), float3(0.29, -0.59, 0.040), float3(0.41, -0.13, 0.055), float3(0.575, 0.57, 0.066) };
constant float3 FALLS[6] = { float3(-1.02, 0.40, 0.050), float3(-0.87, 0.14, 0.034), float3(-0.76, 0.74, 0.052), float3(0.84, 0.46, 0.055), float3(0.95, 0.17, 0.038), float3(1.01, 0.96, 0.050) };

static float pouch(float2 q) { return box(q, float2(0.64, 0.86), q.y > 0.0 ? 0.36 : 0.15); }

// How it catches the light: it is thick in its middle. From -1 to 1.
static float puff(float2 q, float2 half_of) {
    float2 u = clamp(abs(q) / half_of, 0.0, 0.985);
    float2 k = 1.0 - u * u * u * u;
    float h = sqrt(k.x * k.y);
    float2 slope = 0.27 * 2.0 * u * u * u * sign(q) / half_of * k.yx / max(h, 0.05);
    return dot(normalize(float3(slope, 1.0)), float3(-0.622, -0.602, 0.501));
}

// One of them, that ends at `to`. `across` is where it is on it, -1 on its left edge and 1 on its right.
static float run(float2 q, float x, float from, float to, float r, thread float &across) {
    float xc = x + 0.011 * sin(q.y * 4.6 + x * 9.0) + 0.005 * sin(q.y * 11.0 + x * 5.0);
    float t = clamp((q.y - from) / (to - from), 0.0, 1.0);
    float bulb = (q.y - to + r * 1.1) / (r * 1.25);
    float w = r * (0.60 - 0.18 * t) + r * 0.55 * exp(-bulb * bulb) + r * 0.8 * exp(-t * 7.0);
    across = (q.x - xc) / w;
    return length(float2(q.x - xc, max(q.y - to + r, 0.0))) - w;
}

// Thick blood: dark on its right, light on its left, and a glint.
static void thick(thread float4 &out, float far, float across, float glint, float e) {
    float on = in(far, e);
    if (on <= 0.0) return;
    float3 own = rgb(0x860f1a);
    own = mix(own, rgb(0xa51823), in((across + 0.18) * 0.03, e));
    own = mix(own, rgb(0x5a0912), in((0.50 - across) * 0.03, e));
    own = mix(own, rgb(0xd97476), in(glint, e));
    over(out, own, on);
}

// A drop on its way down, `r` wide.
static float falling(float2 q, float r) { return length(q * float2(1.0, q.y < 0.0 ? 0.62 : 1.0)) - r; }

// How far a drop let go of at `from` is after `s` seconds, and whether it still falls.
static float dropped(float from, float s) { return from + 3.6 * s * s; }

// The runs over the bag, as one shape.
static float runs(float2 q, float t, thread float &across, thread float &glint) {
    across = 0.0;
    glint = 1.0;
    // What spilled over its top.
    float sag = 0.018 * sin(q.x * 8.0 + 1.0) + 0.009 * sin(q.x * 19.0) + 0.10 * pow(abs(q.x) / 0.69, 7.0);
    float far = box(q + float2(0.0, 0.838 - sag), float2(0.685, 0.074), 0.074) * 0.9;
    if (abs(q.x) > 0.80 || q.y > 0.70) return max(far, 0.05);
    across = (q.y + 0.865) * -14.0;
    float best = 0.02;
    if (q.y > -0.90) for (int i = 0; i < 8; i++) {
        float3 k = RUNS[i];
        if (abs(q.x - k.x) > 0.16 || q.y > k.y + 0.12) continue;
        float a;
        float to = k.y + 0.012 * sin(t * 0.5 + float(i) * 2.0);
        float d = run(q, k.x, -0.80, to, k.z, a);
        d = max(d, -0.82 - q.y);
        if (q.y > -0.76 && d < best) { best = d; across = a; }
        far = melt(far, d, 0.05);
        glint = min(glint, length((q - float2(k.x - 0.30 * k.z, to - k.z * 1.35)) * float2(1.0, 0.55)) - k.z * 0.17);
    }
    return far;
}

static float tubes(float2 q) {
    float far = box(q - float2(0.0, 0.92), float2(0.062, 0.115), 0.012);
    return min(far, box(float2(abs(q.x) - 0.25, q.y - 0.92), float2(0.055, 0.115), 0.012));
}

static float4 bag_at(float2 p, Cup c, constant Frame &f, texture2d<float> label) {
    float4 out = float4(0);
    float unit = c.unit / 1.16;
    float2 w = (p - c.mid) / unit - float2(0.0, 0.04);
    bool large = c.dish > 1.5;
    if (!large && (abs(w.x) > 1.0 || abs(w.y) > 1.5)) return out;
    float e = 0.6 / (unit * f.scale);
    float t = f.time;
    // It swings from its hook.
    float top = (c.turn - c.mid.y) / unit - 0.04;
    float2 nail = float2(0.0, min(top, -1.1));
    float a = c.lean.x * 0.30 / max(1.0, -nail.y);
    float2 q = turned(w - nail, a) + nail;
    const float2 aside = float2(0.085, 0.125);

    // What is behind it, and the shade of it all.
    float rod = max(max(abs(q.x) - 0.030, q.y + 0.79), top - w.y);
    float2 d = q - aside;
    float shade = min(min(pouch(d), tubes(d)), max(max(abs(d.x) - 0.030, d.y + 0.79), top - w.y));
    float2 spout = turned(float2(0.0, SPOUT) - nail, -a) + nail;
    if (large) {
        float x, g;
        float2 k = w - aside;
        shade = min(shade, max(runs(d, t, x, g), pouch(d) - 0.07));
        if (w.y < 0.4) for (int i = 0; i < 6; i++) if (abs(k.x - FALLS[i].x) < 0.14) shade = min(shade, max(run(k, FALLS[i].x, top, top + FALLS[i].y, FALLS[i].z, x), top - k.y));
        over(out, float3(0), 0.40 * in(shade, e) * step(top, w.y));

        // What was used is on the floor.
        float wide = 0.70 + 0.30 * (1.0 - c.level);
        float2 m = float2(w.x - 0.03, (w.y - FLOOR) / 0.185);
        for (int i = 0; i < 3 && w.y > 1.3; i++) {
            float2 o = m - (i == 0 ? float2(0.05, 0.42) : i == 1 ? float2(0.0, 0.13) : float2(0.0));
            float an = atan2(o.y, o.x);
            float far = length(o);
            float edge = wide * (1.0 + 0.10 * sin(3.0 * an + 1.0) + 0.055 * sin(5.0 * an + 2.0) + 0.018 * sin(9.0 * an));
            float body = (far - edge) / max(length(float2(o.x, o.y / 0.185)) / max(far, 0.001), 1.0);
            if (i == 0) over(out, float3(0), 0.40 * in(body, e));
            else over(out, i == 1 ? 0x560811 : 0x860f1a, in(body, e));
            if (i < 2) continue;
            // It is a little lighter on the side of the light, and rings go through it.
            float in_it = in(body, e);
            float2 l = o - float2(-0.10, -0.16);
            over(out, 0x97141f, in_it * in((length(l) - wide * (0.70 + 0.08 * sin(3.0 * an + 0.4))) * 0.4, e));
            for (int n = 0; n < 3 && c.some > 0.0; n++) {
                float s = fract(t * 0.8 + float(n) / 3.0);
                over(out, 0xb4303a, in_it * (1.0 - s) * in((abs(length(m - float2(spout.x, 0.0)) - 0.10 - 0.46 * s) - 0.020) * 0.5, e));
            }
            float2 g = float2(o.x + wide * 0.42, o.y - 0.44 * wide);
            over(out, 0xd97476, in_it * in((abs(g.y + 0.9 * g.x * g.x - 0.10) - 0.045) * 0.185, e) * in(abs(g.x) - 0.20 * wide, e));
        }
        // What jumps out of it, and what stayed around.
        for (int i = 0; i < 7; i++) {
            float n = float(i);
            if (w.y < 0.6) break;
            float2 at = float2(-0.86 + 1.75 * chance(n), FLOOR + (i % 2 == 0 ? 0.20 + 0.05 * chance(n + 9.0) : -0.17 - 0.06 * chance(n + 5.0)));
            float r = 0.016 + 0.022 * chance(n + 20.0);
            over(out, 0x860f1a, in((length((w - at) * float2(1.0, 2.4)) - r * 1.3) * 0.6, e));
            if (c.some <= 0.0) continue;
            float s = fract(t * 0.9 + n * 0.143);
            float2 v = float2((chance(n + floor(t * 0.9 + n * 0.143) * 7.0) - 0.5) * 1.3, 1.15 + 0.7 * chance(n + 3.0));
            float2 now = float2(spout.x + v.x * s, FLOOR - v.y * s + 1.75 * s * s);
            if (now.y < FLOOR + 0.02) { float far = length(w - now) - r * 0.9; thick(out, far, (w.x - now.x) / r, length(w - now + r * 0.35) - r * 0.2, e); }
        }

        // From above.
        float hem = top + 0.045 + 0.024 * sin(w.x * 5.0 + 2.0) + 0.016 * sin(w.x * 13.0) - 1.2 * pow(max(-w.x - 0.98, 0.0), 1.2);
        float far = w.y - hem;
        float across = 0.3;
        float glint = 1.0;
        float best = 0.03;
        if (w.y < top + 1.1) for (int i = 0; i < 6; i++) {
            float3 n = FALLS[i];
            if (abs(w.x - n.x) > 0.18) continue;
            float x1;
            float to = top + n.y + 0.02 * sin(t * 0.4 + float(i) * 1.7);
            float d1 = run(w, n.x, top, to, n.z, x1);
            if (d1 < best) { best = d1; across = x1; }
            far = melt(far, d1, 0.05);
            glint = min(glint, length((w - float2(n.x - 0.30 * n.z, to - n.z * 1.35)) * float2(1.0, 0.55)) - n.z * 0.17);
        }
        thick(out, max(far, top - w.y), across, glint, e);
        // Now and then, one lets go.
        for (int i = 2; i < 6; i += 3) {
            float s = fmod(t + float(i) * 1.9, 5.3);
            float2 at = float2(FALLS[i].x + 0.008, dropped(top + FALLS[i].y, s));
            if (at.y < FLOOR) { float2 o = w - at; thick(out, falling(o, 0.034), o.x / 0.034, length(o + 0.010) - 0.007, e); }
        }
        // What comes out of it.
        if (c.some > 0.0 && w.y > SPOUT - 0.1 && w.y < FLOOR + 0.05) {
            float down = clamp((w.y - SPOUT) / (FLOOR - SPOUT), 0.0, 1.0);
            float xc = spout.x * (1.0 - 0.25 * down) + 0.010 * sin(w.y * 6.0 - t * 7.0) * down;
            float r = 0.030 - 0.007 * down + 0.055 * exp(-(FLOOR - w.y) / 0.045) + 0.004 * sin(w.y * 17.0 - t * 19.0);
            float body = max(abs(w.x - xc) - r, w.y - FLOOR - 0.012 + 3.0 * (w.x - xc) * (w.x - xc));
            thick(out, body, (w.x - xc) / r, 1.0, e);
        }
    } else over(out, float3(0), 0.40 * in(shade, e) * step(top, w.y));

    // The hook.
    float bright = q.x / 0.030;
    float3 steel = mix(rgb(0xaeb3ad), rgb(0xe0e2da), in((bright + 0.25) * 0.02, e));
    over(out, mix(steel, rgb(0x6f7672), in((0.40 - bright) * 0.02, e)), in(rod, e));

    // The tubes, then the pouch: a hem all around, and its hole.
    float lit = in(tubes(q + float2(0.022, 0.0)), e);
    over(out, mix(rgb(0xb3a89d), rgb(0xe9e2d6), lit), in(tubes(q), e));
    float far = pouch(q);
    float hole = box(q + float2(0.0, 0.765), float2(0.165, 0.030), 0.030);
    float on = in(far, e) * (1.0 - in(hole, e));
    over(out, 0xb9ad9b, on);
    over(out, 0xe9e2d6, on * in(pouch(q + float2(0.018, 0.022)), e));
    // In it: what is left, and what clings above it.
    float inside = in(max(box(q - float2(0.0, 0.055), float2(0.565, 0.745), q.y > 0.0 ? 0.30 : 0.09), -0.66 - q.y), e);
    float light = puff(q - float2(0.0, 0.055), float2(0.60, 0.80));
    float el = e * 2.2;
    float3 own = mix(rgb(0xc2958c), rgb(0xd9b0a6), smoothstep(0.24 - el, 0.24 + el, light));
    own = mix(own, rgb(0xe9cbc1), smoothstep(0.80 - el, 0.80 + el, light));
    float tilt = clamp(c.lean.x * 0.55 + sin(t * 1.3) * 0.004, -0.5, 0.5);
    float face = 0.785 - 1.42 * c.level + tilt * q.x + 0.010 * sin(q.x * 7.0 + t * 2.2) * min(abs(c.lean.x) * 6.0 + 0.25, 1.0);
    // It creeps up the sides.
    face -= 0.022 * exp(-(0.565 - abs(q.x)) / 0.03);
    float3 blood = mix(rgb(0x4d0810), rgb(0x7c0d18), smoothstep(-0.02 - el, -0.02 + el, light));
    blood = mix(blood, rgb(0x9a1520), smoothstep(0.36 - el, 0.36 + el, light));
    blood = mix(blood, rgb(0xad1f2a), smoothstep(0.80 - el, 0.80 + el, light));
    float line = max(0.020, e * 1.2);
    blood = mix(blood, rgb(0xc93a42), in(q.y - face - line, e));
    own = mix(own, blood, in(face - q.y, e) * c.some);
    over(out, own, inside);

    // What is written on it.
    float2 uv = (q - float2(-0.31, -0.485)) / float2(0.62, 0.655);
    float stuck = in(box(q - float2(0.0, -0.1575), float2(0.31, 0.3275), 0.012), e);
    if (stuck > 0.0) {
        over(out, float3(0.10, 0.01, 0.02), 0.30 * in(box(q - float2(0.014, -0.140), float2(0.31, 0.3275), 0.012), e) * (1.0 - stuck));
        float3 paper = label.sample(print, uv).rgb;
        // The right of it turns away from the light.
        over(out, paper * mix(0.90, 1.0, in(q.x - 0.225, e)), stuck);
    }
    // The light on the plastic.
    float shine = min(stick(q, float2(-0.485, -0.46), float2(-0.485, 0.05), 0.017), stick(q, float2(-0.485, 0.15), float2(-0.485, 0.21), 0.017));
    over(out, float3(1.0, 0.95, 0.92), 0.50 * in(shine, e));

    if (large) {
        float across, glint;
        float body = runs(q, t, across, glint);
        thick(out, body, across, glint, e);
        float s = fmod(t + 1.1, 6.7);
        float2 at = float2(RUNS[7].x, dropped(RUNS[7].y, s));
        if (at.y < FLOOR) { float2 o = w - at; thick(out, falling(o, 0.036), o.x / 0.036, length(o + 0.010) - 0.007, e); }
    }
    return out;
}

// --- The eye ------------------------------------------------------------------------------------
//
// It is as open as what is left. The less there is, the more tired it looks. One unit is half of its width.

struct Lids { float top; float low; float top_far; float low_far; float base; float arch; };

static float arch_of(float x) { float k = x - 0.10 * (1.0 - x * x); return (1.0 - k * k) * (1.0 + 0.22 * k * k); }

// Where its lids are over and under a place, and how far that is.
static Lids lids_of(float2 q, float open) {
    Lids l;
    l.arch = arch_of(q.x);
    float slope = (arch_of(q.x + 0.01) - arch_of(q.x - 0.01)) / 0.02;
    l.base = 0.11 - 0.05 * q.x;
    float up = 0.96 * open - 0.24;
    float down = 0.24 + 0.17 * open;
    l.top = l.base - up * l.arch;
    l.low = l.base + down * l.arch;
    l.top_far = (l.top - q.y) / sqrt(1.0 + pow(up * slope + 0.05, 2.0));
    l.low_far = (q.y - l.low) / sqrt(1.0 + pow(down * slope - 0.05, 2.0));
    return l;
}

// A line that follows a lid, `k` times as curved, from `from` to `to`. It is thin at both ends.
static float fold(float2 q, float k, float from, float to, float r) {
    float slope = (arch_of(q.x + 0.01) - arch_of(q.x - 0.01)) / 0.02;
    float along = clamp((q.x - from) / (to - from), 0.0, 1.0);
    float w = r * sqrt(max(4.0 * along * (1.0 - along), 0.0));
    float d = abs(q.y - (0.11 - 0.05 * q.x) - k * arch_of(q.x)) / sqrt(1.0 + pow(k * slope, 2.0));
    return max(d - w, max(from - q.x, q.x - to));
}

static float face_of(float2 q) {
    float x = clamp((q.x - 0.03) / 1.10, -0.9999, 0.9999);
    float k = 1.0 - x * x;
    float base = 0.13 - 0.06 * x;
    float high = 1.17 * pow(k, 0.62);
    float deep = 0.83 * pow(k, 0.72);
    float slope = -2.0 * x / 1.10 * (q.y < base ? 1.17 * 0.62 * pow(k, -0.38) : 0.83 * 0.72 * pow(k, -0.28));
    float d = max(base - high - q.y, q.y - base - deep) / sqrt(1.0 + slope * slope);
    return max(d, abs(q.x - 0.03) - 1.10);
}

// Pointed at one end, from the radius `from` to `to`: one in each of `n` slices, none as long as another.
static float spikes(float2 q, float n, float from, float to, float uneven, float wide, float seed) {
    float r = length(q);
    float each = 6.28318 / n;
    float a = atan2(q.y, q.x) / each;
    float i = floor(a);
    float k = i + 0.5 + (chance(i + seed) - 0.5) * 0.5;
    float end = to + (from < to ? -1.0 : 1.0) * uneven * chance(i + seed + 50.0);
    float s = (r - from) / (end - from);
    return s < 0.0 || s > 1.0 ? 1.0 : abs(a - k) * each * r - wide * (0.6 + 0.6 * chance(i + seed + 90.0)) * (1.0 - s);
}

static float4 eye_at(float2 p, Cup c, constant Frame &f, texture2d<float> veins) {
    float4 out = float4(0);
    float2 q = (p - c.mid) / c.unit;
    if (abs(q.x) > 1.35 || abs(q.y) > 1.35) return out;
    float e = 0.6 / (c.unit * f.scale);
    // Under some size, only what can be seen of it.
    bool fine = c.unit * f.scale > 40.0;
    float open = pow(clamp(c.level, 0.0, 1.0), 0.9) * (1.0 - c.pours);
    float tired = 1.0 - clamp(c.level, 0.0, 1.0);
    Lids l = lids_of(q, open);
    float hole = max(max(l.top_far, l.low_far), abs(q.x) - 1.05);
    // Everything around it ends in its corners.
    float ends = smoothstep(1.05, 0.86, abs(q.x));
    float3 own = float3(f.red, f.green, f.blue);

    // Around it.
    float face = face_of(q);
    over(out, float3(0), 0.42 * in(face_of(q - float2(0.045, 0.085)), e));
    float skin = in(face, e);
    over(out, 0x1d2628, skin);
    if (skin > 0.0) {
        float lash = max(0.017, e * 0.9);
        // Its heavy lid, over it.
        float lid = 0.11 - 0.05 * q.x - (0.62 + 0.24 * open) * l.arch;
        float over_it = in(max(lid - q.y, abs(q.x) - 1.02), e) * in(-l.top_far, e) * step(q.y, l.base + 0.4);
        over(out, mix(rgb(0x2b3033), rgb(0x322c31), tired), skin * over_it);
        // The bags under it.
        float under = 0.24 + 0.17 * open;
        float2 b = q;
        float bag = l.base + (under + 0.25) * l.arch;
        float slack = in(max(q.y - bag, abs(q.x) - 1.0), e) * in(-l.low_far, e) * step(l.base - 0.1, q.y);
        over(out, mix(rgb(0x372b30), rgb(0x3d272f), tired), skin * slack);
        over(out, mix(rgb(0x4a3238), rgb(0x55303a), tired), skin * in(max(q.y - l.base - (under + 0.115) * l.arch, abs(q.x) - 0.93), e) * in(-l.low_far, e) * step(l.base - 0.1, q.y));
        if (fine) {
            // They have veins too.
            float3 v = veins.sample(print, float2(q.x * 0.36 + 0.42, (q.y - l.base) * 0.62 + 0.35)).rgb;
            over(out, 0x60303c, skin * max(over_it, slack) * smoothstep(0.30, 0.55, max(v.r, v.g)));
        }
        over(out, 0x0c1112, skin * in(fold(b, -(0.62 + 0.24 * open), -0.97, 1.02, lash), e));
        over(out, 0x0c1112, skin * in(fold(b, -(0.80 + 0.20 * open), -0.80, 0.90, lash * 0.62), e));
        over(out, 0x0c1112, skin * in(fold(b, under + 0.25, -0.86, 0.95, lash * 0.95), e));
        if (fine) {
            over(out, 0x0c1112, skin * in(fold(b, under + 0.375, -0.62, 0.60, lash * 0.60), e));
            over(out, 0x241a1f, skin * in(fold(b, under + 0.185, -0.70, 0.18, lash * 0.45), e));
            over(out, 0x241a1f, skin * in(fold(b, under + 0.060, -0.25, 0.80, lash * 0.40), e));
        }
        // It is sore.
        over(out, 0x7d3a3c, in(hole - 0.045 * ends, e) * step(l.base - 0.06, q.y));
        over(out, 0x5b2d31, in(hole - 0.034 * ends, e) * step(q.y, l.base - 0.02));
    }

    float seen = in(hole, e);
    if (seen > 0.0) {
        // The white of it, which is not.
        float2 g = q - c.lean;
        float3 white = mix(rgb(0xe9ddd0), rgb(0xe3c3b5), 0.25 + 0.6 * tired);
        white = mix(white, mix(rgb(0xdcb9ab), rgb(0xd09a8e), tired), in(0.80 - length((g - float2(0.02, 0.0)) * float2(1.0, 1.25)), e));
        white = mix(white, mix(rgb(0xcb9a8e), rgb(0xbd776e), tired), in(1.02 - length((g - float2(0.02, 0.02)) * float2(1.0, 1.15)), e));
        if (fine) {
            float beat = 0.03 * pow(max(sin(f.time * 6.6), 0.0), 6.0);
            float3 v = veins.sample(print, g / float2(2.4, 1.6) + 0.5).rgb;
            float ev = 0.16;
            white = mix(white, rgb(0xcc6a63), smoothstep(0.50 - ev - beat, 0.50 + ev - beat, v.b * smoothstep(0.02, 0.55, tired + 0.06)));
            white = mix(white, rgb(0xbd4746), smoothstep(0.50 - ev - beat, 0.50 + ev - beat, v.g));
            white = mix(white, rgb(0x98242a), smoothstep(0.46 - ev - beat, 0.46 + ev - beat, v.r));
        }
        // Its corner.
        float corner = length((q - float2(-0.955, 0.158)) * float2(0.62, 1.0)) - 0.066;
        white = mix(white, rgb(0xb24a4a), in(corner, e));
        white = mix(white, rgb(0xe19c91), in(length((q - float2(-0.915, 0.138)) * float2(0.6, 1.0)) - 0.016, e));

        // What it looks with.
        float2 k = g - float2(-0.05, 0.015);
        float r = length(k);
        const float wide = 0.455;
        float pupil = 0.165 + 0.03 * tired + 0.004 * sin(f.time * 1.7);
        float3 night = rgb(0x0d1516);
        float3 iris = own;
        if (fine) {
            iris = mix(iris, mix(own, night, 0.36), in(spikes(k, 46.0, 0.420, 0.20, 0.10, 0.019, 1.0), e));
            iris = mix(iris, mix(own, rgb(0xf4ead0), 0.34), in(spikes(k, 41.0, pupil, 0.42, 0.13, 0.016, 7.0), e));
            iris = mix(iris, rgb(0xc08f52), in(spikes(k, 29.0, pupil, 0.300, 0.10, 0.017, 21.0), e));
        } else iris = mix(iris, mix(own, rgb(0xf4ead0), 0.30), in(r - 0.32, e));
        iris = mix(iris, mix(own, night, 0.66), in(0.416 - r, e));
        iris = mix(iris, rgb(0x0b0e0f), in(r - pupil, e));
        white = mix(white, mix(rgb(0xc78479), rgb(0xb0605a), tired), in(r - wide - 0.022, e) * (fine ? 1.0 : 0.0));
        white = mix(white, iris, in(r - wide, e));

        // The lid throws its shade on it.
        white = mix(white, night, 0.42 * in(q.y - l.top - (0.10 + 0.05 * open) * sqrt(max(l.arch, 0.0)), e));
        // The window, and what it leaves on the other side.
        float an = (abs(atan2(-k.y, -k.x) - 0.50) - 0.36) * r;
        white = mix(white, rgb(0xfbf7ef), in(max(abs(r - 0.290) - 0.050, an), e));
        white = mix(white, rgb(0xfbf7ef), 0.80 * in(length(k - float2(0.16, 0.185)) - 0.026, e));
        // It is wet along its lower lid.
        float wet = max(0.030, e * 1.4);
        white = mix(white, rgb(0xcf8076), in(-l.low_far - wet, e));
        float tear = 1.0 - pow((q.x + 0.12) / 0.38, 2.0);
        if (fine && tear > 0.0) white = mix(white, rgb(0xf6ddd2), in(abs(l.low_far + wet + 0.012) - 0.009 * tear, e) * smoothstep(0.10, 0.30, open));
        over(out, white, seen);
    }

    // The edge of the lid, and its lashes.
    float lash_line = max(0.032, e * 1.3);
    if (abs(q.x) < 1.05) over(out, 0x070a0b, in(abs(l.top_far + lash_line * 0.35) - lash_line * (0.12 + 0.88 * ends), e));
    if (fine && abs(l.top_far) < 0.30) {
        float up = 0.96 * open - 0.24;
        for (int i = 0; i < 19; i++) {
            float n = float(i);
            float x = -0.86 + 1.78 * (n + 0.6 * (chance(n + 4.0) - 0.5)) / 18.0;
            if (abs(q.x - x) > 0.24) continue;
            float2 from = float2(x, 0.11 - 0.05 * x - up * arch_of(x) + 0.01);
            // Up when it is open, down when it is shut.
            float tall = (0.130 + 0.060 * chance(n + 30.0));
            float2 to = from + float2((x - 0.10) * 0.15 + 0.05 * (chance(n + 60.0) - 0.5), -tall * (open * 1.55 - 0.48));
            float2 d = to - from;
            float s = clamp(dot(q - from, d) / dot(d, d), 0.0, 1.0);
            float2 bent = from + d * s + float2((x - 0.05) * 0.10 * s * (1.0 - s), 0.0);
            over(out, 0x070a0b, in(length(q - bent) - 0.0165 * (1.0 - s), e));
        }
    }
    return out;
}

// Red, green and blue are already multiplied by alpha: what is under it is the panel.
fragment float4 scene(Corner in [[stage_in]], constant Frame &f [[buffer(0)]], constant Cup *cups [[buffer(1)]],
                      texture2d_array<float> wave [[texture(0)]], texture2d_array<float> skin [[texture(1)]],
                      texture2d<float> label [[texture(2)]], texture2d<float> veins [[texture(3)]]) {
    float2 p = in.uv * f.size;
    float4 c = float4(0);
    for (int i = 0; i < f.cups; i++) {
        Cup o = cups[i];
        float4 own = f.kind == BLOOD ? bag_at(p, o, f, label) : f.kind == EYE ? eye_at(p, o, f, veins) : cup_at((p - o.mid) / o.unit, o, i, f, wave, skin);
        c = c * (1.0 - own.a) + own;
    }
    return c;
}

// From the fine picture to the one of the screen.
fragment float4 shrink(Corner in [[stage_in]], texture2d<float> from [[texture(0)]]) { return from.sample(round_off, in.uv); }

// --- Drops --------------------------------------------------------------------------------------

struct Bit { float2 at; float size; float much; };
struct Mark { float4 at [[position]]; float2 uv; float much; };

vertex Mark bit(uint i [[vertex_id]], uint n [[instance_id]], constant Frame &f [[buffer(0)]], constant Bit *bits [[buffer(1)]]) {
    Mark m;
    m.uv = float2(i & 1, i >> 1) * 2.0 - 1.0;
    m.at = float4((bits[n].at + m.uv * bits[n].size) / f.size * float2(2, -2) + float2(-1, 1), 0, 1);
    m.much = bits[n].much;
    return m;
}

fragment float4 bit_colour(Mark m [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float a = m.much * smoothstep(1.0, 0.86, length(m.uv));
    return float4(rgb(0x7a4422) * a, a);
}
)
