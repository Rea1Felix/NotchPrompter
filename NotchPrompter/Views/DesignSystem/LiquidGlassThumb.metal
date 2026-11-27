//
//  LiquidGlassThumb.metal
//  NotchPrompter
//
//  Proportionally scaled clean-room Liquid-Glass refractive squircle shader for
//  compact macOS inspector parameter sliders (~34–38pt height).
//

#include <metal_stdlib>
#if __METAL_VERSION__
#include <SwiftUI/SwiftUI_Metal.h>
#endif

using namespace metal;

namespace {

// MARK: - Exact IEC 61966-2-1 sRGB <-> Linear Transfer

static inline float srgbChannelToLinear(float c) {
    float x = max(c, 0.0f);
    return (x <= 0.04045f) ? (x / 12.92f) : pow((x + 0.055f) / 1.055f, 2.4f);
}

static inline float linearChannelToSrgb(float c) {
    float x = clamp(c, 0.0f, 1.0f);
    return (x <= 0.0031308f) ? (x * 12.92f) : (1.055f * pow(x, 1.0f / 2.4f) - 0.055f);
}

static inline float3 srgbToLinear(float3 c) {
    return float3(
        srgbChannelToLinear(c.r),
        srgbChannelToLinear(c.g),
        srgbChannelToLinear(c.b)
    );
}

static inline float3 linearToSrgb(float3 c) {
    return float3(
        linearChannelToSrgb(c.r),
        linearChannelToSrgb(c.g),
        linearChannelToSrgb(c.b)
    );
}

static inline float4 unpackPremultSrgbToLinear(half4 px) {
    float a = clamp(float(px.a), 0.0f, 1.0f);
    float3 srgb = (a > 1e-4f) ? clamp(float3(px.rgb) / a, 0.0f, 1.0f) : float3(0.0f);
    return float4(srgbToLinear(srgb), a);
}

static inline half4 packLinearToPremultSrgb(float3 linearRgb, float alpha) {
    float a = clamp(alpha, 0.0f, 1.0f);
    float3 shoulder = select(
        linearRgb,
        0.90f + 0.10f * tanh((linearRgb - 0.90f) * 2.8f),
        linearRgb > float3(0.90f)
    );
    float3 srgb = linearToSrgb(clamp(shoulder, 0.0f, 1.0f));
    return half4(half3(srgb * a), half(a));
}

// MARK: - NaN-Safe Continuous Superellipse Squircle SDF & Normals

static inline float squircleCornerNorm(float2 m) {
    float2 m2 = m * m;
    float sum2 = m2.x + m2.y;
    if (sum2 <= 0.0f) {
        return 0.0f;
    }
    float l2 = sqrt(sum2);
    float l4 = sqrt(sqrt(dot(m2, m2)));
    // Blend 68% L2 + 32% L4 -> C2-smooth Apple squircle curvature without pow(0, ...) NaN risk.
    return mix(l2, l4, 0.32f);
}

static inline float sdSquircle(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + float2(r);
    float2 m = max(q, float2(0.0f));
    float corner = squircleCornerNorm(m);
    return corner + min(max(q.x, q.y), 0.0f) - r;
}

static inline float sdSquircleSmooth(float2 p, float2 b, float r, float k) {
    float2 q = abs(p) - b + float2(r);
    float2 m = max(q, float2(0.0f));
    float corner = squircleCornerNorm(m);
    float safeK = max(k, 0.5f);
    float h = clamp(0.5f + 0.5f * (q.y - q.x) / safeK, 0.0f, 1.0f);
    float smaxQ = mix(q.x, q.y, h) + safeK * h * (1.0f - h);
    return corner + min(smaxQ, 0.0f) - r;
}

static inline float2 squircleNormal(float2 p, float2 b, float r, float s) {
    float eps = clamp(0.90f * s, 0.35f, 1.25f);
    float smoothK = 5.0f * s;
    float dx = sdSquircleSmooth(p + float2(eps, 0.0f), b, r, smoothK)
             - sdSquircleSmooth(p - float2(eps, 0.0f), b, r, smoothK);
    float dy = sdSquircleSmooth(p + float2(0.0f, eps), b, r, smoothK)
             - sdSquircleSmooth(p - float2(0.0f, eps), b, r, smoothK);
    float2 g = float2(dx, dy);
    float len = length(g);
    if (len > 1e-4f) {
        return g / len;
    }
    float2 safeP = p / max(b, float2(1.0f));
    float pLen = length(safeP);
    return (pLen > 1e-5f) ? (safeP / pLen) : float2(1.0f, 0.0f);
}

// MARK: - Backdrop Tangential Curvature Filter

struct SwiftUILayerBackdrop {
    SwiftUI::Layer layer;
    inline half4 sample(float2 p) const {
        return layer.sample(p);
    }
};

template <typename Backdrop>
static inline float3 sampleCurvedGlass(Backdrop backdrop, float2 pos, float2 tangent, float blurRadius) {
    float3 c0 = unpackPremultSrgbToLinear(backdrop.sample(pos)).rgb;
    if (blurRadius <= 0.06f) {
        return c0;
    }
    float3 cm1 = unpackPremultSrgbToLinear(backdrop.sample(pos - tangent * (0.55f * blurRadius))).rgb;
    float3 cp1 = unpackPremultSrgbToLinear(backdrop.sample(pos + tangent * (0.55f * blurRadius))).rgb;
    float3 cm2 = unpackPremultSrgbToLinear(backdrop.sample(pos - tangent * (1.15f * blurRadius))).rgb;
    float3 cp2 = unpackPremultSrgbToLinear(backdrop.sample(pos + tangent * (1.15f * blurRadius))).rgb;
    return c0 * 0.28f + (cm1 + cp1) * 0.22f + (cm2 + cp2) * 0.14f;
}

// MARK: - Shared Liquid Glass Core Optical Shading

template <typename Backdrop>
static inline half4 shadeLiquidGlassThumb(
    float2 position,
    float2 thumbCenter,
    float2 thumbHalf,
    float speedNorm,
    float scaleFactor,
    Backdrop backdrop
) {
    float speed = clamp(speedNorm, 0.0f, 1.0f);
    float2 safeHalf = max(thumbHalf, float2(8.0f));
    float s = clamp(
        (scaleFactor > 0.0f) ? scaleFactor : (min(safeHalf.x, safeHalf.y) / 40.0f),
        0.25f,
        1.50f
    );

    float r = min(safeHalf.x, safeHalf.y) * 0.92f;
    float2 p = position - thumbCenter;
    float d = sdSquircle(p, safeHalf, r);
    float4 bg = unpackPremultSrgbToLinear(backdrop.sample(position));

    if (d > 30.0f * s) {
        return packLinearToPremultSrgb(bg.rgb, bg.a);
    }

    float insideAA = smoothstep(0.65f, -0.65f, d);
    float2 n = squircleNormal(p, safeHalf, r, s);
    float2 tangent = float2(-n.y, n.x);

    // 1. Exterior contribution: scaled contact shadow + delicate caustic halo
    float3 extLinear = bg.rgb;
    float extAlpha = bg.a;
    if (insideAA < 0.999f) {
        float dOut = max(d, 0.0f);
        float shadowReach = 6.45f * s;
        float shadow = exp(-dOut / shadowReach) * 0.56f;
        float3 shadowedPremult = bg.rgb * bg.a * (1.0f - shadow);
        float outA = shadow + bg.a * (1.0f - shadow);
        float3 shadowedUnpremult = (outA > 1e-4f) ? (shadowedPremult / outA) : float3(0.0f);

        float causticReach = 2.63f * s;
        float causticEnv = exp(-dOut / causticReach) * (0.015f + 0.095f * speed);
        float2 probePos = position - n * min(dOut + 5.0f * s, 12.0f * s);
        float3 probeAvg = sampleCurvedGlass(backdrop, probePos, tangent, 4.5f * s);
        float localEnergy = clamp(dot(probeAvg, float3(0.299f, 0.587f, 0.114f)) * 2.2f + 0.25f * speed, 0.0f, 1.4f);

        float ang = atan2(n.y, n.x);
        float3 causticHue = float3(
            0.55f + 0.42f * cos(ang * 2.0f + 0.6f),
            0.46f + 0.32f * cos(ang * 2.0f + 2.1f),
            0.64f + 0.36f * cos(ang * 2.0f + 4.1f)
        );
        float3 causticAdd = causticEnv * localEnergy * causticHue * (0.35f + probeAvg * 0.65f);
        extLinear = shadowedUnpremult + causticAdd;
        extAlpha = max(outA, clamp(length(causticAdd) * 1.2f, 0.0f, 1.0f));
    }

    if (insideAA <= 0.001f) {
        return packLinearToPremultSrgb(extLinear, extAlpha);
    }

    // 2. Interior contribution: proportionally scaled crystal refractive bevel
    float rimW = max(2.8f, 9.5f * s);
    float rimMask = smoothstep(-rimW - 0.85f, -rimW + 0.70f, d);
    float tRim = clamp((d + rimW) / rimW, 0.0f, 1.0f);

    float3 glassRimLinear = float3(0.0f);
    if (rimMask > 0.001f) {
        float2 normP = p / safeHalf;
        float normPLen = length(normP);
        float2 radialDir = (normPLen > 1e-4f) ? (normP / normPLen) : n;

        float edgePull = smoothstep(0.60f, 0.96f, tRim) * abs(n.x);
        float lensDome = sin(tRim * 3.14159265f);
        float radialWarp = (tRim - 0.25f) * (4.5f * s);
        float bendMag = (6.2f + 6.8f * speed) * s * (0.45f + 0.55f * lensDome) + radialWarp;
        float2 baseShift = -n * bendMag * (1.0f - 1.35f * edgePull)
                         - radialDir * ((1.5f + 2.8f * speed) * s) * (1.0f - edgePull);

        float dispSpread = (0.95f + 4.45f * speed) * s;
        float2 dispAxis = normalize(n * 0.62f + radialDir * 0.45f + tangent * (0.42f * sign(p.x + 1e-4f)));
        float tangBlur = (1.6f + 6.8f * speed) * s * (0.28f + 0.72f * abs(n.y));

        // 5-band neutral-balanced Cauchy RGB prism (column sums = 2,2,2)
        float3 s0 = sampleCurvedGlass(backdrop, position + baseShift - dispAxis * (1.15f * dispSpread), tangent, tangBlur);
        float3 s1 = sampleCurvedGlass(backdrop, position + baseShift - dispAxis * (0.55f * dispSpread), tangent, tangBlur);
        float3 s2 = sampleCurvedGlass(backdrop, position + baseShift,                                    tangent, tangBlur);
        float3 s3 = sampleCurvedGlass(backdrop, position + baseShift + dispAxis * (0.55f * dispSpread), tangent, tangBlur);
        float3 s4 = sampleCurvedGlass(backdrop, position + baseShift + dispAxis * (1.15f * dispSpread), tangent, tangBlur);

        float3 refracted = 0.5f * (
            s0 * float3(0.86f, 0.28f, 0.08f) +
            s1 * float3(0.56f, 0.48f, 0.16f) +
            s2 * float3(0.28f, 0.56f, 0.42f) +
            s3 * float3(0.08f, 0.52f, 0.74f) +
            s4 * float3(0.22f, 0.16f, 0.60f)
        );

        float refrLuma = dot(refracted, float3(0.2126f, 0.7152f, 0.0722f));
        float3 chromaDelta = refracted - float3(refrLuma);
        float chromaBoost = 0.86f + 0.68f * speed;
        float3 vividRefract = max(float3(refrLuma) + chromaDelta * chromaBoost, float3(0.0f));

        float diag = abs(n.x * n.y) * 2.0f;
        float darkTrough = mix(0.42f, 0.90f, smoothstep(0.12f, 0.74f, tRim)) * (0.66f + 0.34f * pow(diag, 1.3f));
        float glassGain = 1.35f + 0.34f * speed;
        float3 glassBody = vividRefract * glassGain * darkTrough;

        float studioBand = (0.010f + 0.058f * pow(diag, 2.2f)) * smoothstep(0.16f, 0.74f, tRim);
        float sideGlint = pow(abs(n.x), 5.0f) * smoothstep(0.36f, 0.78f, tRim) * smoothstep(0.96f, 0.78f, tRim) * 0.055f;
        float3 studioRefl = float3(0.78f, 0.83f, 0.90f) * (studioBand + sideGlint);

        // 45-degree diagonal Fresnel corner specular catchlights
        float cornerArc = pow(diag, 5.2f) * smoothstep(0.24f, 0.68f, tRim) * smoothstep(1.00f, 0.84f, tRim);
        float keyWeight = 0.82f + 0.24f * clamp(n.x * n.y * 2.0f, -1.0f, 1.0f);
        float specCore = cornerArc * keyWeight * 1.38f;

        float innerCornerFringe = pow(diag, 3.4f) * smoothstep(0.10f, 0.34f, tRim) * smoothstep(0.58f, 0.34f, tRim);
        float outerCornerFringe = pow(diag, 3.4f) * smoothstep(0.62f, 0.84f, tRim) * smoothstep(1.00f, 0.86f, tRim);
        float fringeGain = 0.028f + 0.105f * speed + 0.14f * clamp(refrLuma * 2.0f, 0.0f, 1.0f);
        float3 cornerDisp = innerCornerFringe * float3(0.72f, 0.30f, 0.18f) * fringeGain
                          + outerCornerFringe * float3(0.08f, 0.38f, 0.82f) * fringeGain;

        float envAngle = atan2(n.y, n.x) + (p.x / max(s, 0.1f)) * 0.028f;
        float3 ribbonPalette = float3(
            0.52f + 0.44f * cos(envAngle * 2.0f + 0.4f),
            0.38f + 0.26f * cos(envAngle * 2.0f + 2.0f),
            0.56f + 0.42f * cos(envAngle * 2.0f + 3.9f)
        );
        float energyGate = smoothstep(0.06f, 0.46f, refrLuma);
        float3 liquidRibbon = ribbonPalette * lensDome * energyGate * (0.015f + 0.165f * speed);

        // Razor-crisp outer crystal hairline rim + machined inner bevel lip
        float hairlineReach = max(0.85f, 1.35f * s);
        float outerHairline = smoothstep(-hairlineReach, -0.08f, d);
        float3 hairlineCol = float3(0.085f + 0.72f * pow(diag, 2.8f)) * outerHairline;

        float innerBevelLip = smoothstep(-rimW - 0.1f * s, -rimW + 1.0f * s, d)
                            * smoothstep(-rimW + 2.2f * s, -rimW + 1.0f * s, d);
        float3 innerLipCol = float3(0.045f + 0.075f * clamp(-n.y, 0.0f, 1.0f)) * innerBevelLip;

        glassRimLinear = glassBody
                       + studioRefl
                       + float3(1.0f) * specCore
                       + cornerDisp
                       + liquidRibbon
                       + hairlineCol
                       + innerLipCol;
    }

    // 3. 100% Opaque Satin Anodized Slate Inner Core + Proportional Recessed Groove
    float3 satinCoreLinear = float3(0.0f);
    if (rimMask < 0.999f) {
        float2 innerHalf = max(safeHalf - float2(rimW), float2(4.0f));
        float2 cu = p / innerHalf;

        const float3 cMid = srgbToLinear(float3(0.224f, 0.235f, 0.251f)); // #393c40
        const float3 cTop = srgbToLinear(float3(0.451f, 0.471f, 0.486f)); // #73787c
        const float3 cBot = srgbToLinear(float3(0.247f, 0.267f, 0.286f)); // #3f4449

        float2 topDelta = cu - float2(0.0f, -0.78f);
        float topSheen = exp(-dot(topDelta, topDelta) * 1.45f);
        float botBounce = smoothstep(0.18f, 0.98f, cu.y) * exp(-cu.x * cu.x * 1.45f);

        satinCoreLinear = mix(cMid, cTop, topSheen * 0.88f);
        satinCoreLinear = mix(satinCoreLinear, cBot, botBounce * 0.50f);

        float grooveBand = smoothstep(-rimW - 3.6f * s, -rimW - 1.0f * s, d)
                         * smoothstep(-rimW + 0.6f * s, -rimW - 0.4f * s, d);
        satinCoreLinear *= (1.0f - 0.78f * grooveBand);

        float plateauTopRim = smoothstep(-rimW - 4.4f * s, -rimW - 3.0f * s, d)
                            * smoothstep(-rimW - 2.0f * s, -rimW - 3.0f * s, d)
                            * clamp(-n.y * 0.8f + 0.2f, 0.0f, 1.0f);
        satinCoreLinear += float3(0.028f, 0.032f, 0.036f) * plateauTopRim;
    }

    float3 thumbLinear = mix(satinCoreLinear, glassRimLinear, rimMask);

    float finalAlpha = mix(extAlpha, 1.0f, insideAA);
    float3 finalPremult = mix(extLinear * extAlpha, thumbLinear, insideAA);
    float3 finalLinear = (finalAlpha > 1e-4f) ? (finalPremult / finalAlpha) : float3(0.0f);

    return packLinearToPremultSrgb(finalLinear, finalAlpha);
}

} // anonymous namespace

// MARK: - SwiftUI [[stitchable]] Layer Effect Entrypoint

#if __METAL_VERSION__
[[ stitchable ]] half4 liquidGlassThumb(
    float2 position,
    SwiftUI::Layer layer,
    float2 thumbCenter,
    float2 thumbHalf,
    float speedNorm,
    float scaleFactor
) {
    SwiftUILayerBackdrop backdrop { layer };
    return shadeLiquidGlassThumb(position, thumbCenter, thumbHalf, speedNorm, scaleFactor, backdrop);
}
#endif
