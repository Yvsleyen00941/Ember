let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct Params {
    float4 rect;     // the hot window inside this panel, in points, origin top left
    float2 size;     // panel size in points
    float time, heat, cool, seed, radius, fade, scale, lift, kind;
};
struct V { float4 pos [[position]]; };

vertex V vs(uint i [[vertex_id]], constant float2 *quad [[buffer(0)]], constant Params &u [[buffer(1)]]) {
    float2 p = quad[i] / u.size;
    return { float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1) };
}
static float box(float2 p, float4 r, float rad) {
    float2 h = r.zw * .5, q = abs(p - r.xy - h) - h + rad;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
}
static float grain(float2 p) { p = fract(p * float2(.1031, .1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.31) - .5; }
static float4 over(float4 a, float4 b) { return a + b * (1 - a.a); }   // premultiplied

// back to front: deep to pale, once for heat and once for ice
constant float3 warm[4] = { float3(.84, .25, .27), float3(.96, .40, .26), float3(1, .59, .36), float3(1, .78, .58) };
constant float3 cold[4] = { float3(.30, .42, .82), float3(.47, .59, .92), float3(.70, .78, .96), float3(.90, .94, 1) };

// memory: violet, so it never reads as heat
constant float3 full[4] = { float3(.40, .27, .72), float3(.55, .40, .89), float3(.73, .60, .98), float3(.89, .81, 1) };
#define WARM(i) mix(warm[i], full[i], u.kind)

fragment float4 fs(V in [[stage_in]], constant Params &u [[buffer(1)]]) {
    float2 p = in.pos.xy / u.scale, l = p - u.rect.xy;
    float W = u.rect.z, H = u.rect.w, t = u.time, heat = saturate(u.heat);
    float d = box(p, u.rect, u.radius), up = H - l.y;
    float on = smoothstep(0.0, .06, heat) * u.fade;
    if (on <= 0) return 0;

    // Cooling spreads from the middle of the bottom edge, where the label sits.
    float reach = length(float2(l.x - W * .5, up * 1.4)) / (length(float2(W * .5, H)) + 1);
    float ice = smoothstep(reach, reach + .24, u.cool * 1.26);

    float level = u.lift;
    if (d < -110 && up > level * 1.6 + 60) return 0;   // most of the window is untouched: skip it
    float4 col = 0;

    if (d < 1) {
        // Sheets of warm light standing in the window. Their height is the heat.
        for (int i = 0; i < 4; i++) {
            float f = i, x = l.x / (250 + 85 * f);
            float wave = .62 * sin(x + t * (.34 + .05 * f) + u.seed + f * 2.1) + .38 * sin(x * 2.17 - t * (.27 - .03 * f) + u.seed * 1.7 + f * 4.3) + .5 * sin(x * .41 + t * .11 + f);
            float crest = level * (1 - .235 * f) + wave * min(level * .17, 34.0);
            float s = crest - up;                                   // depth below the crest
            // the sheet in front dims what is just behind it
            float shade = exp(min(s, 0.0) / 16) * step(s, 0.0) * .13;
            col = over(float4(mix(float3(.30, .07, .06), float3(.13, .08, .30), u.kind) * (1 - ice) * shade, shade), col);
            if (s < -1) continue;
            float3 c = mix(WARM(i), cold[i], ice), deep = mix(WARM(max(i - 1, 0)), cold[max(i - 1, 0)], ice);
            float a = .10 + .34 * exp(-s / (22 + level * .16));     // dense at the crest, clear below: the content stays readable
            c = mix(deep, c, exp(-s / 90));
            a *= smoothstep(-.6, .6, s);
            col = over(float4(c * a, a), col);
            // light caught by the crest, stronger where it faces up
            float facing = .35 + .65 * smoothstep(-.6, 1.0, sin(x * 1.3 + t * .3 + f * 1.9 + u.seed));
            float edge = exp(-abs(s - .6) * 1.5) * facing * .85 + exp(-max(s, 0.0) / 9) * step(0.0, s) * .16 * facing;
            float3 ec = mix(mix(float3(1, .95, .88), float3(.97, .94, 1), u.kind), float3(1), ice);
            col = over(float4(ec * edge, edge), col);
        }
        // The source: light pooling along the bottom edge.
        float pool = exp(-up / (5 + level * .2)) * (.45 + .4 * heat);
        col = over(float4(mix(mix(float3(1, .87, .70), float3(.95, .89, 1), u.kind), float3(.95, .98, 1), ice) * pool, pool), col);
        // A thin lit rim, brightest at the bottom, as if the glass itself is warm.
        float low = smoothstep(level * 1.6 + 30, 0.0, up);
        float3 rc = mix(mix(mix(float3(1, .50, .32), float3(.62, .47, .95), u.kind), mix(float3(1, .82, .64), float3(.90, .82, 1), u.kind), low), mix(cold[1], cold[3], low), ice);
        float rim = exp(-abs(d + .9) * 1.25) * (.12 + .78 * low) + exp(min(d, 0.0) / 20) * (.03 + .16 * low);
        col = over(col, float4(rc * rim, rim));
        rim = exp(-abs(d + .9) * 1.6) * low * .7;
        col = over(float4(rc * rim, rim), col);
        col *= smoothstep(.5, -.5, d);
    }
    if (d > -1) {   // what spills onto the desktop: a wide, quiet glow
        float low = smoothstep(level * 1.4 + 40, -40.0, up);
        float g = (exp(-max(d, 0.0) / 7) * .20 + exp(-max(d, 0.0) / 24) * .34) * low * (.45 + .55 * heat) * smoothstep(-.5, .5, d);
        g *= smoothstep(60.0, 40.0, d);
        float3 gc = mix(mix(float3(1, .47, .30), float3(.55, .40, .92), u.kind), cold[1], ice);
        col = over(col, float4(gc * g, g));
    }
    col.rgb += grain(floor(in.pos.xy)) * .075 * col.a;
    col.rgb = clamp(col.rgb, 0.0, col.a);
    return col * on;
}
"""#
