#include <metal_stdlib>
using namespace metal;

// Both the hit test and the shader evaluate the outline in undeformed material space.
struct Vertex {
    float4 point;        // xyz in room points, w = smoothed adhesion
    float4 normal;
    float2 rest;
};

struct Uniforms {
    float2 view;
    float2 fieldSize;
    float tabCenter;
    float tabHalfWidth;
    float tabHalfHeight;
    float radius;
    float blend;
    float unit;
    float grip;
    float fade;
    float4 tint;
    float4 stamp;        // signed UV scale and stamp center in material coordinates
    float2 tilt;
    float spacing;       // distance between same-row centers, zero for a single stamp
};

struct Surface {
    float4 clip [[position]];
    float3 position;
    float3 normal;
    float2 rest;
    float adhesion;
};

float boxDistance(float2 p, float2 size, float radius) {
    float2 q = abs(p) - size + radius;
    return length(max(q, 0.f)) + min(max(q.x, q.y), 0.f) - radius;
}

float bodyDistance(float2 p, constant Uniforms &u, texture2d<float> field) {
    constexpr sampler linearField(address::clamp_to_edge, filter::linear);
    return field.sample(linearField, p / u.fieldSize + .5f).r;
}

float filmDistance(float2 p, constant Uniforms &u, float a) {
    float b = boxDistance(p - float2(u.tabCenter, 0.f),
                          float2(u.tabHalfWidth, u.tabHalfHeight), u.radius);
    float h = max(u.blend - abs(a - b), 0.f) / u.blend;
    return min(a, b) - h * h * u.blend * .25f;
}

float4 clipPoint(float2 p, float2 size) {
    return float4(p / size * float2(2, -2) + float2(-1, 1), 0, 1);
}

vertex Surface filmVertex(uint id [[vertex_id]], const device Vertex *vertices [[buffer(0)]],
                          constant Uniforms &u [[buffer(1)]]) {
    Vertex v = vertices[id];
    constexpr float camera = 1100.f;
    float2 mid = u.view * .5f;
    float2 p = mid + (v.point.xy - mid) * (camera / (camera - v.point.z));
    return {clipPoint(p, u.view), v.point.xyz, v.normal.xyz, v.rest, v.point.w};
}

// The reflected room is procedural. Two bands of windows move across the curl.
float roomLight(float3 ray, float2 where, float unit) {
    float air = mix(.8f, .42f, smoothstep(-.7f, .8f, ray.y));
    float d = dot(where * (.0018f / unit) + ray.xy * .28f, float2(.92f, .39f));
    d -= .54f * floor((d + .27f) / .54f);
    float wide = 1.f - smoothstep(.018f, .062f, abs(d + .05f));
    float thin = 1.f - smoothstep(.004f, .016f, abs(d - .1f));
    return air + 1.25f * wide + .9f * thin;
}

float4 over(float4 under, float3 rgb, float opacity) {
    return float4(rgb * opacity, opacity) + under * (1.f - opacity);
}

// Shallow diffraction grooves split the reflected light into spectral bands.
// The pattern lives on the material, so folds and changing light move the
// colors across the stamp while its outline stays registered to the sheet.
float3 foilLight(float2 uv, float3 ray, float2 tilt) {
    float2 p = uv - .5f;
    float slant = dot(p, float2(.88f, .48f)) + .22f * dot(p, p);
    float angle = dot(ray.xy, float2(.63f, -.4f)) + dot(tilt, float2(.78f, .47f));
    float phase = slant * 1.16f + angle + .54f;
    float3 spectrum = .57f + .43f * cos(6.2831853f * (phase + float3(0.f, -.333f, .333f)));
    float reflection = slant * 2.1f + angle - .14f;
    float glint = powr(saturate(cos(6.2831853f * reflection)), 12.f);
    float line = abs(fract(reflection + .33f) - .5f);
    float streak = 1.f - smoothstep(.004f, .018f + fwidth(reflection), line);
    // Fade out the fine ruling as the sheet turns edge-on or the stamp gets small.
    float grooves = (p.y - p.x * .38f) * 40.f;
    float grain = sin(6.2831853f * grooves) * (1.f - smoothstep(.18f, .45f, fwidth(grooves)));
    float3 foil = mix(spectrum, float3(1.f, .99f, .96f), .08f + .8f * glint + .5f * streak);
    return saturate(foil * (.96f + .055f * grain));
}

fragment float4 plastic(Surface in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                        texture2d<float> field [[texture(1)]],
                        texture2d<float> hologram [[texture(2)]]) {
    float body = bodyDistance(in.rest, u, field);
    float sd = filmDistance(in.rest, u, body);
    float soft = max(fwidth(sd), .001f) * .7f;
    float coverage = 1.f - smoothstep(-soft, soft, sd);
    if (coverage < .003f) discard_fragment();

    float2 mid = u.view * .5f;
    float3 eye = normalize(float3(mid, 1100.f) - in.position);
    float3 n = normalize(in.normal);
    float facing = dot(n, eye);
    if (facing < 0.f) n = -n;
    float stuck = saturate(in.adhesion);
    float onTab = smoothstep(-.5f * u.grip, 2.f * u.grip, body);

    // Light blue absorption, an air gap, and a slightly milkier adhesive side.
    float4 color = float4(0.f, .29f, .71f, 1.f) * .028f;
    color = over(color, saturate(u.tint.rgb), .42f * saturate(u.tint.a));
    float veil = mix(facing <= 0.f ? .085f : .06f, .045f, stuck);
    color = over(color, float3(1.f), veil);
    float3 ray = reflect(-eye, n);
    if (u.stamp.x != 0.f) {
        constexpr sampler stampSampler(address::clamp_to_zero, filter::linear);
        float2 local = in.rest - u.stamp.zw;
        float strength = facing > 0.f ? .93f : .68f;
        float2 lightUV;
        float alpha;
        if (u.spacing > 0.f) {
            // Two interleaved grids let a large stamp cross the old cell boundary.
            // Sample the closest copy in each grid and merge any overlapping ink.
            float2 grid = local / u.spacing;
            float2 a = (fract(grid + float2(.5f, 0.f)) - .5f) * u.spacing;
            float2 b = (fract(grid + float2(0.f, .5f)) - .5f) * u.spacing;
            alpha = max(hologram.sample(stampSampler, a * u.stamp.xy + .5f).r,
                        hologram.sample(stampSampler, b * u.stamp.xy + .5f).r);
            strength *= .68f;
            lightUV = in.rest / (2.5f * u.spacing) + .5f;
        } else {
            lightUV = local * u.stamp.xy + .5f;
            alpha = hologram.sample(stampSampler, lightUV).r;
        }
        color = over(color, foilLight(lightUV, ray, u.tilt), alpha * strength * (1.f - onTab));
    }
    color = over(color, float3(.93f, .94f, .96f), onTab * .6f);

    float2 g = (in.rest - float2(u.tabCenter + 8.5f * u.grip, 0.f)) / u.grip;
    float vertical = min(abs(g.x), abs(abs(g.x) - 3.6f));
    float ridge = (1.f - smoothstep(.45f, 1.05f, vertical))
                * (1.f - smoothstep(4.f, 4.9f, abs(g.y))) * .3f;
    color = over(color, float3(.42f, .44f, .5f), ridge);

    float mirror = mix(.07f, .045f, stuck);
    mirror = min(.5f, mirror + (1.f - mirror) * powr(saturate(1.f - abs(facing)), 4.f));
    float light = roomLight(ray, in.position.xy - mid, u.unit);
    color = over(color, float3(light), mirror);

    // A soft light around the eye makes a narrow specular stripe on a bend.
    float turn = length(n.xy);
    color.rgb += smoothstep(.15f, .3f, turn) * (1.f - smoothstep(.38f, .55f, turn)) * .13f;
    float rim = smoothstep(-1.7f * u.grip, -.3f * u.grip, sd) * .17f;
    color = over(color, float3(.52f), rim);
    return color * coverage * u.fade;
}

struct Shadow {
    float4 clip [[position]];
    float2 rest;
    float lift;
    float adhesion;
};

vertex Shadow shadowVertex(uint id [[vertex_id]], const device Vertex *vertices [[buffer(0)]],
                            constant Uniforms &u [[buffer(1)]]) {
    Vertex v = vertices[id];
    float2 p = v.point.xy + float2(.22f, .46f) * v.point.z;
    return {clipPoint(p, u.view), v.rest, v.point.z, v.point.w};
}

fragment float4 shadowMask(Shadow in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                           texture2d<float> field [[texture(1)]]) {
    float body = bodyDistance(in.rest, u, field);
    float sd = filmDistance(in.rest, u, body);
    float soft = max(fwidth(sd), .001f);
    float inside = 1.f - smoothstep(-soft, soft, sd);
    float tab = smoothstep(-.5f * u.grip, 2.f * u.grip, body);
    float density = .022f * (1.f - saturate(in.adhesion))
                  + .075f * smoothstep(0.f, 20.f * u.unit, in.lift);
    float alpha = density * mix(1.f, 1.25f, tab) * inside * u.fade;
    return float4(alpha, 0, 0, alpha);
}

struct Screen {
    float4 clip [[position]];
    float2 uv;
};

vertex Screen screenVertex(uint id [[vertex_id]]) {
    float2 p = float2(id == 1 ? 3.f : -1.f, id == 2 ? 3.f : -1.f);
    return {float4(p, 0, 1), p * float2(.5f, -.5f) + .5f};
}

constexpr sampler linearClamp(address::clamp_to_edge, filter::linear);

fragment float blurMask(Screen in [[stage_in]], texture2d<float> mask [[texture(0)]],
                        constant float2 &step [[buffer(0)]]) {
    float2 a = step * 1.384615f, b = step * 3.230769f;
    float sum = mask.sample(linearClamp, in.uv).r * .227027f;
    sum += (mask.sample(linearClamp, in.uv + a).r + mask.sample(linearClamp, in.uv - a).r) * .316216f;
    sum += (mask.sample(linearClamp, in.uv + b).r + mask.sample(linearClamp, in.uv - b).r) * .070270f;
    return sum;
}

fragment float4 shadowColor(Screen in [[stage_in]], texture2d<float> mask [[texture(0)]]) {
    return float4(0, 0, 0, mask.sample(linearClamp, in.uv).r);
}
