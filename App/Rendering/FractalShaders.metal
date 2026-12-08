#include <metal_stdlib>
using namespace metal;

struct EscapeUniforms {
  float centerRealHi;
  float centerRealLo;
  float centerImagHi;
  float centerImagLo;
  float scaleHi;
  float scaleLo;
  float juliaRealHi;
  float juliaRealLo;
  float juliaImagHi;
  float juliaImagLo;
  float viewportWidth;
  float viewportHeight;
  uint maxIterations;
  uint fractalKind; // 0 = Mandelbrot, 1 = Julia
};

struct ColorUniforms {
  float paletteOffset;
  float paletteDensity;
  uint isSmoothColoring; // 1 = Smooth, 0 = Banded
  uint padding0;
  float4 stop0;
  float4 stop1;
  float4 stop2;
  float4 stop3;
  float4 stop4;
  float4 interiorColor;
};

struct VertexOut {
  float4 position [[position]];
  float2 uv;
};

// Full-screen triangle with zero vertex buffer overhead
vertex VertexOut fractalVertex(uint vertexID [[vertex_id]]) {
  float2 positions[3] = {
    float2(-1.0f, -1.0f),
    float2(3.0f, -1.0f),
    float2(-1.0f, 3.0f)
  };
  VertexOut out;
  out.position = float4(positions[vertexID], 0.0f, 1.0f);
  out.uv = positions[vertexID] * 0.5f + 0.5f;
  return out;
}

// ============================================================================
// Emulated Double-Float (hi + lo IEEE-754 float2, ~48-bit mantissa)
// Compiled with MTL_FAST_MATH = NO so Knuth twoSum and Dekker twoProd are exact.
// ============================================================================

inline float2 twoSum(float a, float b) {
  float s = a + b;
  float v = s - a;
  float e = (a - (s - v)) + (b - v);
  return float2(s, e);
}

inline float2 quickTwoSum(float a, float b) {
  float s = a + b;
  float e = b - (s - a);
  return float2(s, e);
}

inline float2 twoProd(float a, float b) {
  float p = a * b;
  float e = fma(a, b, -p);
  return float2(p, e);
}

inline float2 dsAdd(float2 a, float2 b) {
  float2 s = twoSum(a.x, b.x);
  float2 t = twoSum(a.y, b.y);
  s.y += t.x;
  s = quickTwoSum(s.x, s.y);
  s.y += t.y;
  return quickTwoSum(s.x, s.y);
}

inline float2 dsSub(float2 a, float2 b) {
  return dsAdd(a, float2(-b.x, -b.y));
}

inline float2 dsMul(float2 a, float2 b) {
  float2 p = twoProd(a.x, b.x);
  p.y += a.x * b.y + a.y * b.x;
  return quickTwoSum(p.x, p.y);
}

inline float2 dsSqr(float2 a) {
  float2 p = twoProd(a.x, a.x);
  p.y += 2.0f * a.x * a.y;
  return quickTwoSum(p.x, p.y);
}

// Pass 1: Compute and cache (smoothNu, bandedNu) into an offscreen RG32Float texture.
// Interior pixels store (-1.0, -1.0). Only re-runs when fractal geometry or iterations change.
fragment float2 fractalEscapeFragment(
  VertexOut in [[stage_in]],
  constant EscapeUniforms &u [[buffer(0)]]
) {
  float dx = in.position.x - (u.viewportWidth * 0.5f);
  float dy = (u.viewportHeight * 0.5f) - in.position.y;

  float2 scale = float2(u.scaleHi, u.scaleLo);
  float2 px = dsAdd(float2(u.centerRealHi, u.centerRealLo), dsMul(float2(dx, 0.0f), scale));
  float2 py = dsAdd(float2(u.centerImagHi, u.centerImagLo), dsMul(float2(dy, 0.0f), scale));

  float2 zr;
  float2 zi;
  float2 cr;
  float2 ci;

  if (u.fractalKind == 1u) {
    zr = px;
    zi = py;
    cr = float2(u.juliaRealHi, u.juliaRealLo);
    ci = float2(u.juliaImagHi, u.juliaImagLo);
  } else {
    zr = float2(0.0f, 0.0f);
    zi = float2(0.0f, 0.0f);
    cr = px;
    ci = py;

    // Fast cardioid and period-2 bulb interior skip at shallow zoom levels
    if (u.scaleHi > 1e-4f) {
      float rx = cr.x - 0.25f;
      float iy2 = ci.x * ci.x;
      float q = rx * rx + iy2;
      if (q * (q + rx) < 0.249f * iy2) {
        return float2(-1.0f, -1.0f);
      }
      float bx = cr.x + 1.0f;
      if (bx * bx + iy2 < 0.062f) {
        return float2(-1.0f, -1.0f);
      }
    }
  }

  float2 zr2 = dsSqr(zr);
  float2 zi2 = dsSqr(zi);
  uint n = 0u;
  bool escaped = false;

  for (; n < u.maxIterations; n++) {
    if (zr2.x + zi2.x > 16.0f) {
      escaped = true;
      break;
    }
    float2 zri = dsMul(zr, zi);
    zi = dsAdd(float2(zri.x * 2.0f, zri.y * 2.0f), ci);
    zr = dsAdd(dsSub(zr2, zi2), cr);
    zr2 = dsSqr(zr);
    zi2 = dsSqr(zi);
  }

  if (!escaped) {
    return float2(-1.0f, -1.0f);
  }

  float modVal = sqrt(zr2.x + zi2.x);
  float logZn = log2(max(modVal, 1.000001f));
  float smoothNu = max(0.0f, float(n) + 1.0f - log2(max(logZn, 1e-6f)));
  return float2(smoothNu, float(n));
}

inline float3 cosineLerp(float3 a, float3 b, float t) {
  float mu = (1.0f - cos(t * 3.14159265359f)) * 0.5f;
  return mix(a, b, mu);
}

inline float3 samplePaletteGradient(float nu, constant ColorUniforms &u) {
  float3 c0 = u.stop0.rgb;
  float3 c1 = u.stop1.rgb;
  float3 c2 = u.stop2.rgb;
  float3 c3 = u.stop3.rgb;
  float3 c4 = u.stop4.rgb;

  float t = fract(nu * 0.032f * u.paletteDensity + u.paletteOffset);
  if (t < 0.24f) {
    return cosineLerp(c0, c1, t / 0.24f);
  } else if (t < 0.50f) {
    return cosineLerp(c1, c2, (t - 0.24f) / 0.26f);
  } else if (t < 0.74f) {
    return cosineLerp(c2, c3, (t - 0.50f) / 0.24f);
  } else if (t < 0.90f) {
    return cosineLerp(c3, c4, (t - 0.74f) / 0.16f);
  } else {
    return cosineLerp(c4, c0, (t - 0.90f) / 0.10f);
  }
}

// Pass 2: Lightweight colour mapping from the cached escape-time field.
// Runs at full display refresh rate for live colour cycling, palette switching,
// offset/density scrubbing, Smooth/Banded toggling, and interior changes.
fragment float4 fractalColorFragment(
  VertexOut in [[stage_in]],
  texture2d<float, access::read> escapeField [[texture(0)]],
  constant ColorUniforms &u [[buffer(0)]]
) {
  uint2 coord = uint2(in.position.xy);
  uint2 maxCoord = uint2(escapeField.get_width() - 1u, escapeField.get_height() - 1u);
  float2 field = escapeField.read(min(coord, maxCoord)).rg;

  if (field.x < 0.0f) {
    return float4(u.interiorColor.rgb, 1.0f);
  }

  float nu = (u.isSmoothColoring != 0u) ? field.x : field.y;
  return float4(samplePaletteGradient(nu, u), 1.0f);
}
