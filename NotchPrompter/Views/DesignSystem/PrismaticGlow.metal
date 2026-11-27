#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>

using namespace metal;

namespace {

constant float TWO_PI = 6.28318530717958647692;
constant float HALF_PI = 1.57079632679489661923;

struct ContourSample {
    float d;  // Signed distance: < 0 inside shape, 0 on border, > 0 outside
    float u;  // Uniform Euclidean arc-length parameter in [0, 1)
};

/// Exact analytical SDF and uniform arc-length parameter `u` for a floating rounded rectangle,
/// walking clockwise starting at the top-left corner tangent.
inline ContourSample evaluateFloatingContour(float2 p, float w, float h, float cornerRadius) {
    float r = clamp(cornerRadius, 4.0, min(w, h) * 0.5);
    float2 halfSize = float2(w * 0.5, h * 0.5);
    float2 q = p - halfSize;
    float2 innerHalf = max(float2(0.0), halfSize - r);

    float2 dVec = abs(q) - innerHalf;
    float d = length(max(dVec, 0.0)) + min(max(dVec.x, dVec.y), 0.0) - r;

    float lh = 2.0 * innerHalf.x;
    float lv = 2.0 * innerHalf.y;
    float lc = HALF_PI * r;
    float totalLen = max(1e-4, 2.0 * lh + 2.0 * lv + 4.0 * lc);

    float s = 0.0;
    if (abs(q.x) > innerHalf.x && abs(q.y) > innerHalf.y) {
        if (q.x > 0.0 && q.y < 0.0) {
            // Top-right corner
            float2 delta = q - float2(innerHalf.x, -innerHalf.y);
            float theta = clamp(atan2(delta.x, -delta.y), 0.0, HALF_PI);
            s = lh + theta * r;
        } else if (q.x > 0.0 && q.y >= 0.0) {
            // Bottom-right corner
            float2 delta = q - float2(innerHalf.x, innerHalf.y);
            float theta = clamp(atan2(delta.y, delta.x), 0.0, HALF_PI);
            s = lh + lc + lv + theta * r;
        } else if (q.x <= 0.0 && q.y >= 0.0) {
            // Bottom-left corner
            float2 delta = q - float2(-innerHalf.x, innerHalf.y);
            float theta = clamp(atan2(-delta.x, delta.y), 0.0, HALF_PI);
            s = 2.0 * lh + 2.0 * lc + lv + theta * r;
        } else {
            // Top-left corner
            float2 delta = q - float2(-innerHalf.x, -innerHalf.y);
            float theta = clamp(atan2(-delta.y, -delta.x), 0.0, HALF_PI);
            s = 2.0 * lh + 3.0 * lc + 2.0 * lv + theta * r;
        }
    } else {
        // Straight Voronoi zones (both outside and inside the box)
        bool verticalDominant = (dVec.x > dVec.y);
        if (!verticalDominant && q.y < 0.0) {
            // Top edge
            s = clamp(q.x + innerHalf.x, 0.0, lh);
        } else if (verticalDominant && q.x >= 0.0) {
            // Right edge
            s = lh + lc + clamp(q.y + innerHalf.y, 0.0, lv);
        } else if (!verticalDominant && q.y >= 0.0) {
            // Bottom edge
            s = lh + 2.0 * lc + lv + clamp(innerHalf.x - q.x, 0.0, lh);
        } else {
            // Left edge
            s = 2.0 * lh + 3.0 * lc + lv + clamp(innerHalf.y - q.y, 0.0, lv);
        }
    }

    float u = fract(s / totalLen);
    return ContourSample{d, u};
}

/// Exact analytical SDF and uniform arc-length parameter `u` for the docked Apple notch-fused
/// U-contour (`s` concave top shoulders + `r` convex bottom corners), matching `NotchFusedShape`.
inline ContourSample evaluateDockedContour(float2 p, float w, float h, float topShoulderR, float bottomCornerR) {
    float sRad = max(0.0, min(topShoulderR, min(w * 0.12, h * 0.35)));
    float rRad = max(0.0, min(bottomCornerR, min((w - 2.0 * sRad) * 0.45, max(4.0, h - sRad) * 0.5)));

    float halfW = w * 0.5;
    float sideX = halfW - sRad;
    float cornerCenterX = max(0.0, sideX - rRad);
    float cornerCenterY = max(sRad, h - rRad);

    float lShoulder = HALF_PI * sRad;
    float lSide = max(0.0, cornerCenterY - sRad);
    float lBotCorner = HALF_PI * rRad;
    float lBotHalf = cornerCenterX;
    float halfPerimeter = max(1e-4, lShoulder + lSide + lBotCorner + lBotHalf);
    float totalLen = 2.0 * halfPerimeter;

    float dxFromCenter = p.x - halfW;
    float ax = abs(dxFromCenter);
    float y = p.y;

    // 1. Closest point on concave top shoulder arc centered at (halfW, sRad), radius sRad
    float bestDist = 1e9;
    float bestS = 0.0;

    if (sRad > 1e-4) {
        float2 vSh = float2(ax - halfW, y - sRad);
        float theta = 0.0;
        if (vSh.x <= 0.0 && vSh.y <= 0.0) {
            theta = atan2(-vSh.y, -vSh.x); // 0 at (sideX, sRad), pi/2 at (halfW, 0)
        } else if (vSh.x > 0.0 && vSh.y <= 0.0) {
            theta = HALF_PI;
        } else if (vSh.x <= 0.0 && vSh.y > 0.0) {
            theta = 0.0;
        } else {
            float dTip = length(float2(ax - halfW, y));
            float dJoin = length(float2(ax - sideX, y - sRad));
            theta = (dTip < dJoin) ? HALF_PI : 0.0;
        }
        float2 closestSh = float2(halfW - cos(theta) * sRad, sRad - sin(theta) * sRad);
        float distSh = length(float2(ax, y) - closestSh);
        bestDist = distSh;
        bestS = (HALF_PI - theta) * sRad; // 0 at top bezel tip, lShoulder at (sideX, sRad)
    }

    // 2. Vertical side segment: x = sideX, y in [sRad, cornerCenterY]
    {
        float cy = clamp(y, sRad, cornerCenterY);
        float distSide = length(float2(ax - sideX, y - cy));
        if (distSide < bestDist) {
            bestDist = distSide;
            bestS = lShoulder + (cy - sRad);
        }
    }

    // 3. Bottom convex corner arc: center (cornerCenterX, cornerCenterY), radius rRad
    if (rRad > 1e-4) {
        float2 vBc = float2(ax - cornerCenterX, y - cornerCenterY);
        float theta = 0.0;
        if (vBc.x >= 0.0 && vBc.y >= 0.0) {
            theta = atan2(vBc.y, vBc.x); // 0 at right tangent (sideX, cornerCenterY), pi/2 at bottom
        } else if (vBc.x >= 0.0 && vBc.y < 0.0) {
            theta = 0.0;
        } else if (vBc.x < 0.0 && vBc.y >= 0.0) {
            theta = HALF_PI;
        } else {
            float dTop = length(float2(ax - sideX, y - cornerCenterY));
            float dBot = length(float2(ax - cornerCenterX, y - h));
            theta = (dBot < dTop) ? HALF_PI : 0.0;
        }
        float2 closestBc = float2(cornerCenterX + cos(theta) * rRad, cornerCenterY + sin(theta) * rRad);
        float distBc = length(float2(ax, y) - closestBc);
        if (distBc < bestDist) {
            bestDist = distBc;
            bestS = lShoulder + lSide + theta * rRad;
        }
    }

    // 4. Bottom horizontal half-segment: y = h, ax in [0, cornerCenterX]
    {
        float cx = clamp(ax, 0.0, cornerCenterX);
        float distBot = length(float2(ax - cx, y - h));
        if (distBot < bestDist) {
            bestDist = distBot;
            bestS = lShoulder + lSide + lBotCorner + (cornerCenterX - cx);
        }
    }

    // Exact inside/outside classification
    bool isInside = false;
    if (y >= 0.0 && y <= h) {
        if (y < sRad) {
            if (ax <= sideX) {
                isInside = true;
            } else if (ax < halfW) {
                isInside = length(float2(ax - halfW, y - sRad)) > sRad;
            }
        } else if (y <= cornerCenterY) {
            isInside = (ax < sideX);
        } else {
            if (ax <= cornerCenterX) {
                isInside = true;
            } else {
                isInside = length(float2(ax - cornerCenterX, y - cornerCenterY)) < rRad;
            }
        }
    }

    float signedD = isInside ? -bestDist : bestDist;
    float sFull = (dxFromCenter < 0.0) ? bestS : (totalLen - bestS);
    float u = fract(sFull / totalLen);
    return ContourSample{signedD, u};
}

/// Silky cinematic rainbow spectrum evaluator with independent diffused aura (`softness -> 1.0`)
/// and sharp incandescent core + prism sparks (`softness -> 0.0`).
inline half4 evalSpectrum(float u, float phase, float time, float softness) {
    // Signed circular distance from orbital focal crest in [-0.5, 0.5]
    float dRaw = fract(u - phase + 0.5) - 0.5;
    float absD = abs(dRaw);

    // Velvety restrained aura envelope vs crisp refined edge core
    float sigmaCrest = mix(0.115, 0.235, softness);
    float crest = exp(-(absD * absD) / (2.0 * sigmaCrest * sigmaCrest));

    float sigmaCore = mix(0.032, 0.115, softness);
    float whiteCore = exp(-(absD * absD) / (2.0 * sigmaCore * sigmaCore));

    // Subtle breathing opposite-side counter-glow
    float dOpp = abs(abs(dRaw) - 0.5);
    float counter = exp(-(dOpp * dOpp) / (2.0 * 0.15 * 0.15));

    // Gentle organic fluid harmonics (no harsh high-frequency zebra striping)
    float theta = u * TWO_PI;
    float waveA = sin(theta * 9.0 - time * 1.4);
    float waveB = cos(theta * 15.0 + time * 0.9);
    float organicWave = 0.58 * waveA + 0.42 * waveB;
    float sparkMask = crest * (1.0 - 0.70 * whiteCore) * max(0.0, 1.0 - softness * 3.4);

    // Saturated sRGB prism palette
    const float3 pureWhite     = float3(1.000, 0.992, 1.000);
    const float3 electricBlue  = float3(0.231, 0.510, 0.965);  // #3B82F6
    const float3 luminousCyan  = float3(0.133, 0.827, 0.933);  // #22D3EE
    const float3 solarYellow   = float3(0.992, 0.878, 0.278);  // #FDE047
    const float3 radiantOrange = float3(0.984, 0.573, 0.235);  // #FB923C
    const float3 vividMagenta  = float3(0.910, 0.475, 0.976);  // #E879F9
    const float3 softLilac     = float3(0.753, 0.518, 0.988);  // #C084FC

    // C1-continuous rainbow dispersion wings converging smoothly to pureWhite at dRaw = 0
    // and to shared softLilac at the antipode (wNorm = 1.0) so dRaw = +/-0.5 wraps seamlessly.
    float3 wingColor;
    float wingSpan = mix(0.24, 0.38, softness);
    float wNorm = clamp(absD / wingSpan, 0.0, 1.0);
    if (dRaw >= 0.0) {
        // Warm wing: White -> Solar Yellow -> Radiant Orange -> Vivid Magenta -> Soft Lilac
        if (wNorm < 0.22) {
            wingColor = mix(pureWhite, solarYellow, smoothstep(0.0, 0.22, wNorm));
        } else if (wNorm < 0.48) {
            wingColor = mix(solarYellow, radiantOrange, smoothstep(0.22, 0.48, wNorm));
        } else if (wNorm < 0.76) {
            wingColor = mix(radiantOrange, vividMagenta, smoothstep(0.48, 0.76, wNorm));
        } else {
            wingColor = mix(vividMagenta, softLilac, smoothstep(0.76, 1.0, wNorm));
        }
    } else {
        // Cool wing: White -> Luminous Cyan -> Electric Blue -> Vivid Magenta -> Soft Lilac
        if (wNorm < 0.22) {
            wingColor = mix(pureWhite, luminousCyan, smoothstep(0.0, 0.22, wNorm));
        } else if (wNorm < 0.48) {
            wingColor = mix(luminousCyan, electricBlue, smoothstep(0.22, 0.48, wNorm));
        } else if (wNorm < 0.76) {
            wingColor = mix(electricBlue, vividMagenta, smoothstep(0.48, 0.76, wNorm));
        } else {
            wingColor = mix(vividMagenta, softLilac, smoothstep(0.76, 1.0, wNorm));
        }
    }

    float counterMix = clamp(0.5 + 0.35 * sin(theta * 3.0 + time * 0.7), 0.0, 1.0);
    float3 counterColor = mix(luminousCyan, vividMagenta, counterMix);

    float wAmbient = 0.008;
    float wCounter = 0.045 * counter;
    float wCrest = crest * 1.05;
    float wSum = max(1e-4, wAmbient + wCounter + wCrest);

    float3 rgb = (softLilac * wAmbient + counterColor * wCounter + wingColor * wCrest) / wSum;

    // Restrained pearlescent dispersion inside the crest wings
    float luma = dot(rgb, float3(0.2126, 0.7152, 0.0722));
    rgb = mix(float3(luma), rgb, mix(0.76, 0.64, softness));
    rgb.r += sparkMask * (0.06 * waveA - 0.03 * waveB);
    rgb.g += sparkMask * (0.05 * waveB + 0.03 * waveA);
    rgb.b += sparkMask * (0.06 * waveB - 0.03 * waveA);

    // Softer white core lift so highlight stays luminous without harsh clipping
    float coreLift = whiteCore * mix(0.74, 0.52, softness);
    rgb = clamp(mix(rgb, pureWhite, coreLift), 0.0, 1.0);

    float intensity = 0.008 + 0.035 * counter + crest * mix(0.78, 0.66, softness) + 0.14 * whiteCore;
    intensity += sparkMask * max(0.0, organicWave) * 0.08;

    return half4(half3(rgb), half(intensity));
}

/// Unified 4-layer optical prismatic border shader using exact analytical SDF,
/// uniform arc-length perimeter parameterization, spatial Gaussian falloff, and IGN dithering.
///
/// - `cardRect`: `(originX, originY, width, height)` inside the view's local point coordinate space.
/// - `radii`: `(dockedFlag, topShoulderRadius, bottomCornerRadius, floatingCornerRadius)`.
/// - `params`: `(phase, scale, timeSeconds, mode)` where `mode == 0` is under-fill (24px + 9px)
///   and `mode == 1` is over-fill (2px + 0px specular rim).
inline half4 prismaticGlowImpl(
    float2 position,
    half4 currentColor,
    float4 cardRect,
    float4 radii,
    float4 params
) {
    (void)currentColor;

    float2 p = position - cardRect.xy;
    float w = max(1.0, cardRect.z);
    float h = max(1.0, cardRect.w);

    bool isDocked = radii.x > 0.5;
    float phase = params.x;
    float scale = max(0.0, params.y);
    float timeSeconds = params.z;
    bool isOverFill = params.w > 0.5;

    if (scale <= 0.0005) {
        return half4(0.0h);
    }

    ContourSample cs = isDocked
        ? evaluateDockedContour(p, w, h, radii.y, radii.z)
        : evaluateFloatingContour(p, w, h, radii.w);

    // Smooth top-bezel emergence when docked to MacBook notch (zero Voronoi discontinuity, no y=10pt cutoff)
    float bezelFade = 1.0;
    if (isDocked) {
        if (p.y < 0.0) {
            return half4(0.0h);
        }
        float fadeStart = isOverFill ? 1.5 : 0.0;
        float fadeEnd   = isOverFill ? min(22.0, h * 0.28) : min(30.0, h * 0.40);
        float rawFade   = smoothstep(fadeStart, fadeEnd, p.y);
        bezelFade = isOverFill ? rawFade : (rawFade * rawFade);
        if (bezelFade <= 0.0005) {
            return half4(0.0h);
        }
    }

    float3 accumRGB = float3(0.0);
    float accumAlpha = 0.0;

    if (!isOverFill) {
        // Mode 0: Restrained atmospheric 24px + 9px mist strictly outside interior
        float outMask = smoothstep(-0.5, 1.0, cs.d);
        float boundaryFade = smoothstep(40.0, 11.0, cs.d);
        float envelope = outMask * boundaryFade * bezelFade;

        if (envelope <= 0.0005) {
            return half4(0.0h);
        }

        float dOut = max(0.0, cs.d);
        float g24 = exp(-(dOut * dOut) / (2.0 * 15.5 * 15.5));
        float g9  = exp(-(dOut * dOut) / (2.0 * 5.2 * 5.2));

        half4 spec24 = evalSpectrum(cs.u, phase, timeSeconds, 1.0);
        half4 spec9  = evalSpectrum(cs.u, phase, timeSeconds, 0.55);

        float a24 = min(1.0, float(spec24.a) * 0.17 * scale) * g24 * envelope;
        float a9  = min(1.0, float(spec9.a) * 0.24 * scale) * g9 * envelope;

        // Screen-blend 24px and 9px contributions smoothly
        float3 c24 = float3(spec24.rgb) * a24;
        float3 c9  = float3(spec9.rgb) * a9;
        accumRGB = c24 + c9 - c24 * c9;
        accumAlpha = clamp(a24 + a9 - a24 * a9, 0.0, 1.0);
    } else {
        // Mode 1: Refined over-fill 2px glass sheen + 0px crisp specular core
        float boundaryFade = smoothstep(9.0, 1.5, cs.d);
        float envelope = boundaryFade * bezelFade;

        if (envelope <= 0.0005) {
            return half4(0.0h);
        }

        float g2 = exp(-(cs.d * cs.d) / (2.0 * 1.8 * 1.8));
        float g0 = smoothstep(1.05, 0.18, abs(cs.d));

        half4 spec2 = evalSpectrum(cs.u, phase, timeSeconds, 0.25);
        half4 spec0 = evalSpectrum(cs.u, phase, timeSeconds, 0.0);

        float a2 = min(1.0, float(spec2.a) * 0.28 * scale) * g2 * envelope;
        float a0 = min(1.0, float(spec0.a) * 0.50 * scale) * g0 * envelope;

        float3 c2 = float3(spec2.rgb) * a2;
        float3 c0 = float3(spec0.rgb) * a0;
        accumRGB = c2 + c0 - c2 * c0;
        accumAlpha = clamp(a2 + a0 - a2 * a0, 0.0, 1.0);
    }

    if (accumAlpha <= 0.0005) {
        return half4(0.0h);
    }

    // Interleaved Gradient Noise (IGN) film dithering (±0.6 / 255.0) to eliminate dark halo banding
    float ign = fract(52.9829189 * fract(dot(position, float2(0.06711056, 0.00583715))));
    accumRGB = clamp(accumRGB + float3((ign - 0.5) * (1.2 / 255.0)), 0.0, accumAlpha);

    return half4(half3(accumRGB), half(accumAlpha));
}

} // namespace

[[ stitchable ]] half4 prismaticGlow(
    float2 position,
    half4 currentColor,
    float4 cardRect,
    float4 radii,
    float4 params
) {
    return prismaticGlowImpl(position, currentColor, cardRect, radii, params);
}

[[ stitchable ]] half4 prismaticGlowUnder(
    float2 position,
    half4 currentColor,
    float4 cardRect,
    float4 radii,
    float4 params
) {
    return prismaticGlowImpl(position, currentColor, cardRect, radii, float4(params.xyz, 0.0));
}

[[ stitchable ]] half4 prismaticGlowOver(
    float2 position,
    half4 currentColor,
    float4 cardRect,
    float4 radii,
    float4 params
) {
    return prismaticGlowImpl(position, currentColor, cardRect, radii, float4(params.xyz, 1.0));
}

/// Single-pass unified shader rendering Under-fill (24px+9px), Surface Fill + Sheen + Rim,
/// and Over-fill (2px+0px) in one GPU pass with zero offscreen blend layers.
/// - `fillInfo`: `(fillR, fillG, fillB, showTopSheenFlag)`
/// - `params`: `(phase, scale, timeSeconds, isActiveFlag)`
[[ stitchable ]] half4 prismaticGlowUnified(
    float2 position,
    half4 currentColor,
    float4 cardRect,
    float4 radii,
    float4 fillInfo,
    float4 params
) {
    (void)currentColor;

    float2 p = position - cardRect.xy;
    float w = max(1.0, cardRect.z);
    float h = max(1.0, cardRect.w);

    bool isDocked = radii.x > 0.5;
    float phase = params.x;
    float scale = max(0.0, params.y);
    float timeSeconds = params.z;
    bool isActive = params.w > 0.5;

    ContourSample cs = isDocked
        ? evaluateDockedContour(p, w, h, radii.y, radii.z)
        : evaluateFloatingContour(p, w, h, radii.w);

    // Anti-aliased interior mask (1 inside shape, 0 outside)
    float insideMask = smoothstep(0.65, -0.65, cs.d);
    if (isDocked && p.y < 0.0) {
        insideMask = 0.0;
    }

    // Surface fill + optional top soft sheen + resting 0.75pt contour rim
    float3 surfaceRGB = fillInfo.rgb;
    if (fillInfo.w > 0.5 && insideMask > 0.001) {
        float yFrac = clamp(p.y / h, 0.0, 1.0);
        float sheen = 0.0;
        if (yFrac < 0.22) {
            sheen = mix(0.07, 0.02, yFrac / 0.22);
        } else if (yFrac < 0.42) {
            sheen = mix(0.02, 0.0, (yFrac - 0.22) / 0.20);
        }
        surfaceRGB += float3(sheen);
    }

    float rimFade = 1.0;
    if (isDocked) {
        rimFade = (p.y < 0.0) ? 0.0 : smoothstep(0.0, 2.0, p.y);
    }
    float rimStroke = smoothstep(0.90, 0.15, abs(cs.d)) * rimFade;
    float rimOpacity = isActive ? 0.10 : 0.14;
    surfaceRGB = clamp(surfaceRGB + float3(rimOpacity * rimStroke), 0.0, 1.0);

    if (scale <= 0.0005) {
        float a = insideMask + (1.0 - insideMask) * rimOpacity * rimStroke;
        float3 premul = mix(float3(rimOpacity * rimStroke), surfaceRGB, insideMask);
        return half4(half3(premul), half(clamp(a, 0.0, 1.0)));
    }

    // Smooth top-bezel emergence when docked to MacBook notch
    float bezelUnder = 1.0;
    float bezelOver = 1.0;
    if (isDocked) {
        if (p.y < 0.0) {
            return half4(0.0h);
        }
        float rawUnder = smoothstep(0.0, min(30.0, h * 0.40), p.y);
        bezelUnder = rawUnder * rawUnder;
        bezelOver = smoothstep(1.5, min(22.0, h * 0.28), p.y);
    }

    // Mode 0: Restrained atmospheric 24px + 9px mist strictly outside interior
    float3 underRGB = float3(0.0);
    float underAlpha = 0.0;
    float outMask = smoothstep(-0.5, 1.0, cs.d);
    float underBoundary = smoothstep(40.0, 11.0, cs.d);
    float envUnder = outMask * underBoundary * bezelUnder;
    if (envUnder > 0.0005) {
        float dOut = max(0.0, cs.d);
        float g24 = exp(-(dOut * dOut) / (2.0 * 15.5 * 15.5));
        float g9  = exp(-(dOut * dOut) / (2.0 * 5.2 * 5.2));

        half4 spec24 = evalSpectrum(cs.u, phase, timeSeconds, 1.0);
        half4 spec9  = evalSpectrum(cs.u, phase, timeSeconds, 0.55);

        float a24 = min(1.0, float(spec24.a) * 0.17 * scale) * g24 * envUnder;
        float a9  = min(1.0, float(spec9.a) * 0.24 * scale) * g9 * envUnder;

        float3 c24 = float3(spec24.rgb) * a24;
        float3 c9  = float3(spec9.rgb) * a9;
        underRGB = c24 + c9 - c24 * c9;
        underAlpha = clamp(a24 + a9 - a24 * a9, 0.0, 1.0);
    }

    // Mode 1: Refined over-fill 2px + 0px crisp specular core
    float3 overRGB = float3(0.0);
    float overAlpha = 0.0;
    float overBoundary = smoothstep(9.0, 1.5, cs.d);
    float envOver = overBoundary * bezelOver;
    if (envOver > 0.0005) {
        float g2 = exp(-(cs.d * cs.d) / (2.0 * 1.8 * 1.8));
        float g0 = smoothstep(1.05, 0.18, abs(cs.d));

        half4 spec2 = evalSpectrum(cs.u, phase, timeSeconds, 0.25);
        half4 spec0 = evalSpectrum(cs.u, phase, timeSeconds, 0.0);

        float a2 = min(1.0, float(spec2.a) * 0.28 * scale) * g2 * envOver;
        float a0 = min(1.0, float(spec0.a) * 0.50 * scale) * g0 * envOver;

        float3 c2 = float3(spec2.rgb) * a2;
        float3 c0 = float3(spec0.rgb) * a0;
        overRGB = c2 + c0 - c2 * c0;
        overAlpha = clamp(a2 + a0 - a2 * a0, 0.0, 1.0);
    }

    // Composite: over-fill screen-blended atop (interior fill over under-fill)
    float3 baseRGB = mix(underRGB, surfaceRGB, insideMask);
    float baseAlpha = mix(underAlpha, 1.0, insideMask);

    float3 outRGB = baseRGB + overRGB - baseRGB * overRGB;
    float outAlpha = clamp(baseAlpha + overAlpha - baseAlpha * overAlpha, 0.0, 1.0);

    if (outAlpha <= 0.0005) {
        return half4(0.0h);
    }

    // IGN film dithering on glowing outer halo (skip pure solid black interior)
    if (insideMask < 0.999) {
        float ign = fract(52.9829189 * fract(dot(position, float2(0.06711056, 0.00583715))));
        outRGB = clamp(outRGB + float3((ign - 0.5) * (1.2 / 255.0)), 0.0, outAlpha);
    }

    return half4(half3(outRGB), half(outAlpha));
}
