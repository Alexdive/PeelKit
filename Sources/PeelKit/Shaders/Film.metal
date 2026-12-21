#include <metal_stdlib>
using namespace metal;

// Both the hit test and the shader evaluate the outline in undeformed material space.
struct Vertex {
    float4 point;        // xyz in room points, w = smoothed adhesion
    float4 normal;
    float2 rest;
    float2 history;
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
    uint material;
    float4 alternate;
    uint4 options;       // glitter, release line, emboss, crease memory
    float4 prints;       // reverse and tab aspects, cover and seal flags
    float4 backing;      // room center and signed scales
    float4 body;         // width, height, grip direction, partial peel
    uint bubbleCount;
};

struct AirPocket {
    float4 lobe;       // material center, radius, stable outline seed
    float2x2 shape;
    float2 pressure;   // retained imprint of the fingertip
};

struct Surface {
    float4 clip [[position]];
    float3 position;
    float3 normal;
    float2 rest;
    float adhesion;
    float crease;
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
    return {clipPoint(p, u.view), v.point.xyz, v.normal.xyz, v.rest, v.point.w, v.normal.w};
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

// Stable material-space grain. Every flake has a fixed location and its own
// facet angle, so only its intensity changes as the sheet or phone moves.
float grainAt(float2 cell) {
    float3 h = fract(float3(cell.xyx) * float3(.1031f, .1030f, .0973f));
    h += dot(h, h.yzx + 33.33f);
    return fract((h.x + h.y) * h.z);
}

float4 finishColor(float4 base, float2 p, float3 ray, constant Uniforms &u) {
    float2 incident = ray.xy + u.tilt * .72f;
    float sweep = dot(incident, float2(.77f, .38f)) + dot(p, float2(.004f, .002f));
    float shine = powr(saturate(.5f + .5f * cos(10.f * sweep)), 5.f);
    switch (u.material) {
        case 1: {
            float frost = grainAt(floor(p * 2.4f));
            return over(base, float3(.92f, .96f, 1.f), .24f + .12f * frost + .06f * shine);
        }
        case 2:
            return over(base, float3(.92f, .98f, 1.f), .24f * shine);
        case 3: case 4: {
            float brush = grainAt(floor(p * float2(.04f, 3.4f)));
            float3 metal = u.material == 3 ? float3(.79f, .85f, .93f) : float3(1.f, .68f, .24f);
            float3 reflected = mix(metal * (.52f + .32f * brush), float3(1.f, .99f, .93f), shine);
            return over(base, reflected, .58f + .16f * shine);
        }
        case 5: {
            float3 pearl = .79f + .21f * cos(8.5f * sweep + float3(0.f, 2.1f, 4.2f));
            return over(base, pearl, .36f + .24f * shine);
        }
        default: return base;
    }
}

float4 glitter(float4 base, float2 p, float3 ray, float2 tilt) {
    float2 q = p / 4.8f;
    float2 cell = floor(q);
    float h = grainAt(cell);
    float j = grainAt(cell + 8.81f);
    float2 d = (fract(q) - (.23f + .54f * float2(h, j))) * 4.8f;
    float phase = dot(ray.xy + tilt, float2(h - .45f, j - .42f)) * 2.8f + h;
    float flash = powr(saturate(cos(6.283f * phase)), 16.f);
    float delta = max(.15f, fwidth(p.x) * .6f);
    float dotSize = .23f + .44f * flash;
    float point = 1.f - smoothstep(dotSize - delta, dotSize + delta, length(d));
    float star = exp(-min(abs(d.x), abs(d.y)) * 6.f - length(d) * 1.2f);
    float3 tint = .83f + .17f * cos(h * 6.283f + float3(0.f, 2.1f, 4.2f));
    return over(base, tint, saturate(point * (.24f + flash) + star * flash));
}

// Signed distance to the exposed adhesive around all pockets. A smooth
// union keeps a single outline as the air flows through a narrow neck.
float2 pocketField(float2 p, constant AirPocket *air, uint count) {
    float2 field = float2(1e4f, 1.f);
    for (uint i = 0; i < count; ++i) {
        float4 lobe = air[i].lobe;
        float radius = lobe.z;
        if (radius < .08f) continue;
        float2 q = p - lobe.xy;
        if (max(abs(q.x), abs(q.y)) > 2.f * radius + 3.f) continue;

        // The pad indents the near rim while air escapes around its sides.
        // Shear each strip parallel to the push without changing its area.
        float2 push = air[i].pressure;
        float load = length(push);
        if (load > .001f) {
            float across = dot(q, float2(-push.y, push.x)) / (radius * load);
            float bow = .415f * exp(-3.5f * across * across) - .196f;
            q -= radius * push * bow;
        }
        q = air[i].shape * q;

        // Irregular adhesion pins the perimeter. Keep its small deviations
        // fixed during a drag so the outline doesn't boil between frames.
        float r = length(q);
        float2 v = q / max(.01f, r);
        uint seed = uint(lobe.w) % 3;
        if (seed == 1) v = v.yx;
        if (seed == 2) v = -v;
        float2 v2 = float2(v.x * v.x - v.y * v.y, 2.f * v.x * v.y);
        float2 v3 = float2(dot(v2, float2(v.x, -v.y)), dot(v2, v.yx));
        float2 v5 = float2(dot(v3, float2(v2.x, -v2.y)), dot(v3, v2.yx));
        float ripple = .060f * v3.x + .028f * v5.y + .016f * dot(v5, v2.yx) + .019f * v5.x * v5.y;
        // Tension softens the pinned edges while the air is moving.
        float d = r - radius - ripple * (1.f - .48f * load) * min(r, radius);
        float k = max(.1f, .58f * min(radius, field.y));
        float h = saturate(.5f + .5f * (field.x - d) / k);
        field = mix(field, float2(d, radius), h);
        field.x -= k * h * (1.f - h);
    }
    return field;
}

// A shallow gap under a continuous sheet. The center stays nearly flat.
// Reflections bend only in the narrow strip where the film meets the glue.
float4 airPockets(float4 base, float2 p, float stuck, float3 eye, thread float3 &normal,
                  constant Uniforms &u, constant AirPocket *air) {
    if (u.bubbleCount == 0) return base;
    float2 field = pocketField(p, air, u.bubbleCount);
    float pixel = max(.01f, .5f * (length(dfdx(p)) + length(dfdy(p))));
    float2 gradient = float2(dfdx(field.x), dfdy(field.x)) / pixel;
    float scale = max(.65f, length(gradient));
    float d = field.x / scale;
    if (field.x > max(2.f * pixel, 1.7f) || stuck < .01f) return base;

    float2 direction = gradient / scale;
    float2 light = normalize(float2(-.65f, -.76f) + clamp(u.tilt, -1.f, 1.f) * .56f);
    float angle = dot(direction, light);
    float inside = 1.f - smoothstep(-pixel, pixel, d);
    float pressure = dot(direction, float2(.79f, .61f));
    float width = clamp(field.y * .245f, 1.2f, 6.5f) * (.96f + .32f * pressure);
    float gap = saturate(-d / width);
    float wedge = inside * (1.f - smoothstep(.02f, 1.f, gap));
    normal = normalize(normal + float3(direction * (.074f * stuck * wedge), 0.f));

    // The unbonded patch scatters a little more light than intact adhesive.
    // A fine dark contact line and a pale inner edge sit on the same plane.
    float contact = 1.f - smoothstep(.0f, max(.72f, 1.35f * pixel), abs(d - .15f));
    float lip = 1.f - smoothstep(.0f, max(.77f, 1.5f * pixel), abs(d + .59f));
    base = over(base, float3(.018f, .052f, .082f), stuck * contact * (.48f - .15f * angle));
    base = over(base, float3(.88f, .94f, .96f), stuck * inside * (.098f + .045f * wedge));

    // Thin-film interference fades as the air gap widens. The fringe
    // spacing changes around the perimeter and with the viewing angle.
    float phase = gap * (19.f + 2.f * angle) + 3.8f * dot(direction, u.tilt + eye.xy);
    float3 fringe = .55f + .36f * cos(phase * float3(.83f, 1.f, 1.23f) + float3(.2f, 1.8f, 3.6f));
    float strength = smoothstep(2.f, 8.f, width / pixel);
    base = over(base, fringe, stuck * wedge * strength * (.205f + .085f * angle));
    return over(base, float3(.96f, .985f, 1.f), stuck * lip * (.31f + .23f * angle));
}

constexpr sampler printSampler(address::clamp_to_zero, filter::linear);

float stampAlpha(texture2d<float> image, float2 rest, float4 stamp, float spacing) {
    float2 local = rest - stamp.zw;
    if (spacing == 0.f) return image.sample(printSampler, local * stamp.xy + .5f).r;
    // Nearest copy in each of the two staggered grids.
    float2 grid = local / spacing;
    float2 a = (fract(grid + float2(.5f, 0.f)) - .5f) * spacing;
    float2 b = (fract(grid + float2(0.f, .5f)) - .5f) * spacing;
    return max(image.sample(printSampler, a * stamp.xy + .5f).r,
               image.sample(printSampler, b * stamp.xy + .5f).r);
}

float4 printImage(float4 base, texture2d<float> image, float2 p, float2 box, float aspect, float strength) {
    float2 fit = float2(aspect, 1.f) * min(box.x / aspect, box.y);
    float4 ink = image.sample(printSampler, p / fit + .5f) * strength;
    return ink + base * (1.f - ink.a);
}

// The cover and the residual print live on the backing, even under a curl.
// Draw the same triangles at their original positions with adhesion history.
struct Backing {
    float4 clip [[position]];
    float2 rest;
    float adhesion;
    float released;
};

vertex Backing backingVertex(uint id [[vertex_id]], const device Vertex *vertices [[buffer(0)]],
                             constant Uniforms &u [[buffer(1)]]) {
    Vertex v = vertices[id];
    float2 p = u.backing.xy + v.rest * u.backing.zw;
    return {clipPoint(p, u.view), v.rest, v.point.w, v.history.x};
}

fragment float4 backingColor(Backing in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                             texture2d<float> field [[texture(1)]],
                             texture2d<float> cover [[texture(2)]], texture2d<float> seal [[texture(3)]]) {
    float sd = bodyDistance(in.rest, u, field);
    float soft = max(fwidth(sd), .01f);
    float coverage = 1.f - smoothstep(-soft, soft, sd);
    float2 p = in.rest * float2(u.body.z, 1.f);
    float4 result = float4(0.f);
    if (u.prints.z != 0.f) {
        result = cover.sample(printSampler, p / u.body.xy + .5f) * smoothstep(.29f, .64f, in.adhesion);
    }
    if (u.prints.w != 0.f) {
        float2 q = float2x2(.94f, .342f, -.342f, .94f) * p / float2(49.f, 23.f);
        q.x += floor(q.y) * .5f;
        float ink = seal.sample(printSampler, fract(q)).a;
        float exposed = smoothstep(.24f, .68f, in.released);
        result = over(result, float3(.24f, .04f, .16f), ink * .52f * exposed);
    }
    return result * coverage * u.fade;
}

fragment float4 plastic(Surface in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                        constant AirPocket *air [[buffer(2)]],
                        texture2d<float> field [[texture(1)]],
                        texture2d<float> hologram [[texture(2)]],
                        texture2d<float> alternate [[texture(3)]],
                        texture2d<float> back [[texture(4)]],
                        texture2d<float> tabPrint [[texture(5)]]) {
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
    float turn = length(n.xy);
    color = airPockets(color, in.rest, stuck * (1.f - onTab), eye, n, u, air);
    float3 ray = reflect(-eye, n);
    color = finishColor(color, in.rest, ray, u);
    if (u.options.x != 0) color = glitter(color, in.rest, ray, u.tilt);
    if (u.options.w != 0) {
        float2 d = float2(dfdx(in.crease), dfdy(in.crease));
        float glint = dot(d, float2(1.f, -.45f)) * 9.f + .06f * sin(in.rest.y * 3.f);
        color = over(color, glint > 0.f ? float3(1.f) : float3(.07f, .09f, .13f),
                     min(.46f, abs(glint) * in.crease));
    }

    if (facing < 0.f && u.prints.x > 0.f) {
        color = printImage(color, back, in.rest * float2(-u.body.z, 1.f), u.body.xy * .72f, u.prints.x, 1.f - onTab);
    } else if (u.stamp.x != 0.f) {
        float alpha = stampAlpha(hologram, in.rest, u.stamp, u.spacing);
        float strength = (facing > 0.f ? .93f : .68f) * (1.f - onTab);
        if (u.options.z != 0) {
            // Sample the height on both sides of the point. The bevel rotates
            // with the material and stays visible on a small repeated stamp.
            float edge = min(1.1f, .075f / max(abs(u.stamp.x), u.stamp.y));
            float2 dx = float2(edge, 0.f), dy = dx.yx;
            float2 slope = float2(stampAlpha(hologram, in.rest - dx, u.stamp, u.spacing)
                                - stampAlpha(hologram, in.rest + dx, u.stamp, u.spacing),
                                  stampAlpha(hologram, in.rest - dy, u.stamp, u.spacing)
                                - stampAlpha(hologram, in.rest + dy, u.stamp, u.spacing));
            float2 source = float2(-.62f * u.body.z, -.78f) + .7f * (ray.xy + u.tilt);
            float relief = dot(slope, source);
            color = over(color, float3(1.f), .1f * alpha * strength);
            color = over(color, relief > 0.f ? float3(1.f) : float3(.02f, .06f, .15f),
                         saturate(abs(relief)) * strength * .82f);
        } else {
            if (u.alternate.x != 0.f) {
                float second = stampAlpha(alternate, in.rest, u.alternate, u.spacing);
                float angle = ray.x * .72f + ray.y * .28f + u.tilt.x + .12f * u.tilt.y;
                alpha = mix(alpha, second, smoothstep(.06f, .30f, angle));
            }
            float2 lightUV = (in.rest - u.stamp.zw) * u.stamp.xy + .5f;
            if (u.spacing > 0.f) {
                lightUV = in.rest / (2.5f * u.spacing) + .5f;
                strength *= .68f;
            }
            color = over(color, foilLight(lightUV, ray, u.tilt), alpha * strength);
        }
    }
    if (u.options.y != 0 && u.body.w > 0.f) {
        float distance = abs(stuck - .49f) / max(fwidth(stuck), .001f);
        float line = 1.f - smoothstep(.45f, 2.35f, distance);
        float3 gleam = mix(float3(1.f), foilLight(in.rest / u.body.xy + .5f, ray, u.tilt), .38f);
        color = over(color, gleam, line * .86f * (1.f - onTab));
    }
    color = over(color, float3(.93f, .94f, .96f), onTab * .6f);

    float2 g = (in.rest - float2(u.tabCenter + 8.5f * u.grip, 0.f)) / u.grip;
    float vertical = min(abs(g.x), abs(abs(g.x) - 3.6f));
    float ridge = (1.f - smoothstep(.45f, 1.05f, vertical))
                * (1.f - smoothstep(4.f, 4.9f, abs(g.y))) * .3f;
    if (u.prints.y > 0.f) {
        color = printImage(color, tabPrint, g * float2(u.body.z, 1.f), float2(15.f, 13.f), u.prints.y, onTab);
    } else {
        color = over(color, float3(.42f, .44f, .5f), ridge);
    }

    float mirror = mix(.07f, .045f, stuck);
    mirror = min(.5f, mirror + (1.f - mirror) * powr(saturate(1.f - abs(facing)), 4.f));
    float light = roomLight(ray, in.position.xy - mid, u.unit);
    color = over(color, float3(light), mirror);

    // A soft light around the eye makes a narrow specular stripe on a bend.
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
