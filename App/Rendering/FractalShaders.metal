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

struct PerturbFloatUniforms {
  float refOffsetRe;
  float refOffsetIm;
  float scale;
  float viewportWidth;
  float viewportHeight;
  float juliaRe;
  float juliaIm;
  uint maxIterations;
  uint orbitLength;
  uint fractalKind; // 0 = Mandelbrot, 1 = Julia
};

struct PerturbScaledUniforms {
  float refOffsetReM;
  int refOffsetReE;
  float refOffsetImM;
  int refOffsetImE;
  float scaleM;
  int scaleE;
  float viewportWidth;
  float viewportHeight;
  float juliaRe;
  float juliaIm;
  uint maxIterations;
  uint orbitLength;
  uint fractalKind; // 0 = Mandelbrot, 1 = Julia
};

struct ColorUniforms {
  float paletteOffset;
  float paletteDensity;
  uint isSmoothColoring; // 1 = Smooth, 0 = Banded
  uint hasPreviewTransform; // 0 = direct 1:1, 1 = affine preview, 2 = blank interior
  float previewScale;
  float previewOffsetX;
  float previewOffsetY;
  float drawableWidth;
  float drawableHeight;
  float padding0;
  float padding1;
  float padding2;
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

inline float2 computeSmoothEscape(uint n, float mag2) {
  float modVal = sqrt(mag2);
  float logZn = log2(max(modVal, 1.000001f));
  float smoothNu = max(0.0f, float(n) + 1.0f - log2(max(logZn, 1e-6f)));
  return float2(smoothNu, float(n));
}

// ============================================================================
// Pass 1A: Shallow/Medium Zoom (< 1e11x) via Emulated Double-Float
// ============================================================================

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

  return computeSmoothEscape(n, zr2.x + zi2.x);
}

// ============================================================================
// Pass 1B: Deep Zoom Perturbation (1e11x ..< 1e30x) with Zhuoran Rebasing
// ============================================================================

fragment float2 fractalPerturbFloatFragment(
  VertexOut in [[stage_in]],
  constant PerturbFloatUniforms &u [[buffer(0)]],
  device const float2 *refOrbit [[buffer(1)]]
) {
  if (u.orbitLength == 0u) {
    return float2(-1.0f, -1.0f);
  }

  float dx = in.position.x - (u.viewportWidth * 0.5f);
  float dy = (u.viewportHeight * 0.5f) - in.position.y;
  float2 dc = float2(u.refOffsetRe + dx * u.scale, u.refOffsetIm + dy * u.scale);

  if (u.fractalKind == 0u) {
    // Mandelbrot perturbation with single-pass Zhuoran rebasing
    float2 dz = float2(0.0f, 0.0f);
    uint m = 0u;

    for (uint n = 0u; n < u.maxIterations; n++) {
      float2 Z = refOrbit[m];
      float2 fullZ = Z + dz;
      float fullMag2 = dot(fullZ, fullZ);
      if (fullMag2 > 16.0f) {
        return computeSmoothEscape(n, fullMag2);
      }

      if (m > 0u && (fullMag2 < dot(dz, dz) || (m + 1u >= u.orbitLength && u.orbitLength > 1u))) {
        dz = fullZ;
        m = 0u;
        Z = refOrbit[0];
      }

      float twoZr = 2.0f * Z.x;
      float twoZi = 2.0f * Z.y;
      float nextRe = (twoZr * dz.x - twoZi * dz.y) + (dz.x * dz.x - dz.y * dz.y) + dc.x;
      float nextIm = (twoZr * dz.y + twoZi * dz.x) + (2.0f * dz.x * dz.y) + dc.y;
      dz = float2(nextRe, nextIm);
      m++;
      if (m >= u.orbitLength) {
        m = 0u;
      }
    }
    return float2(-1.0f, -1.0f);
  }

  // Julia perturbation (dz_0 = z_0 - z_ref, dz_{n+1} = 2*Z_m*dz + dz^2)
  float2 dz = dc;
  uint m = 0u;
  uint n = 0u;
  for (; n < u.maxIterations && m < u.orbitLength; n++) {
    float2 Z = refOrbit[m];
    float2 fullZ = Z + dz;
    float fullMag2 = dot(fullZ, fullZ);
    if (fullMag2 > 16.0f) {
      return computeSmoothEscape(n, fullMag2);
    }

    if (m + 1u >= u.orbitLength) {
      // Reference orbit escaped early; seamlessly continue in direct float from fullZ
      float2 z = fullZ;
      for (uint k = n; k < u.maxIterations; k++) {
        float mag2 = dot(z, z);
        if (mag2 > 16.0f) {
          return computeSmoothEscape(k, mag2);
        }
        z = float2(z.x * z.x - z.y * z.y + u.juliaRe, 2.0f * z.x * z.y + u.juliaIm);
      }
      return float2(-1.0f, -1.0f);
    }

    float twoZr = 2.0f * Z.x;
    float twoZi = 2.0f * Z.y;
    float nextRe = (twoZr * dz.x - twoZi * dz.y) + (dz.x * dz.x - dz.y * dz.y);
    float nextIm = (twoZr * dz.y + twoZi * dz.x) + (2.0f * dz.x * dz.y);
    dz = float2(nextRe, nextIm);
    m++;
  }

  return float2(-1.0f, -1.0f);
}

// ============================================================================
// Pass 1C: Extreme Deep Zoom (>= 1e30x, up to 1e1000x+) via FloatExp2
// ============================================================================

struct FloatExp2 {
  float2 m;
  int e;
};

inline FloatExp2 fe2Normalize(FloatExp2 a) {
  float maxComp = max(abs(a.m.x), abs(a.m.y));
  if (maxComp == 0.0f) {
    return { float2(0.0f), -1000000 };
  }
  int expDelta = 0;
  frexp(maxComp, expDelta);
  return { ldexp(a.m, -expDelta), a.e + expDelta };
}

inline FloatExp2 fe2FromFloat2(float2 v) {
  return fe2Normalize({ v, 0 });
}

inline float2 fe2ToFloat2(FloatExp2 a) {
  if (a.e < -126) {
    return float2(0.0f);
  }
  return ldexp(a.m, min(a.e, 126));
}

inline FloatExp2 fe2Add(FloatExp2 a, FloatExp2 b) {
  bool aZero = (a.m.x == 0.0f && a.m.y == 0.0f);
  bool bZero = (b.m.x == 0.0f && b.m.y == 0.0f);
  if (aZero) { return b; }
  if (bZero) { return a; }

  int diff = a.e - b.e;
  if (diff >= 0) {
    if (diff > 30) { return a; }
    return fe2Normalize({ a.m + ldexp(b.m, -diff), a.e });
  } else {
    if (-diff > 30) { return b; }
    return fe2Normalize({ ldexp(a.m, diff) + b.m, b.e });
  }
}

inline FloatExp2 fe2MulFloat2(FloatExp2 a, float2 z) {
  float2 p = float2(a.m.x * z.x - a.m.y * z.y, a.m.x * z.y + a.m.y * z.x);
  return fe2Normalize({ p, a.e });
}

inline FloatExp2 fe2Sqr(FloatExp2 a) {
  float2 s = float2(a.m.x * a.m.x - a.m.y * a.m.y, 2.0f * a.m.x * a.m.y);
  return fe2Normalize({ s, a.e * 2 });
}

fragment float2 fractalPerturbScaledFragment(
  VertexOut in [[stage_in]],
  constant PerturbScaledUniforms &u [[buffer(0)]],
  device const float2 *refOrbit [[buffer(1)]]
) {
  if (u.orbitLength == 0u) {
    return float2(-1.0f, -1.0f);
  }

  float dx = in.position.x - (u.viewportWidth * 0.5f);
  float dy = (u.viewportHeight * 0.5f) - in.position.y;

  FloatExp2 pixDelta = fe2Normalize({ float2(dx * u.scaleM, dy * u.scaleM), u.scaleE });
  FloatExp2 refRe = fe2Normalize({ float2(u.refOffsetReM, 0.0f), u.refOffsetReE });
  FloatExp2 refIm = fe2Normalize({ float2(0.0f, u.refOffsetImM), u.refOffsetImE });
  FloatExp2 dc = fe2Add(fe2Add(refRe, refIm), pixDelta);

  if (u.fractalKind == 0u) {
    FloatExp2 dz = { float2(0.0f), -1000000 };
    uint m = 0u;

    for (uint n = 0u; n < u.maxIterations; n++) {
      float2 Z = refOrbit[m];
      float2 dzFloat = fe2ToFloat2(dz);
      float2 fullZ = Z + dzFloat;
      float fullMag2 = dot(fullZ, fullZ);
      if (fullMag2 > 16.0f) {
        return computeSmoothEscape(n, fullMag2);
      }

      if (m > 0u) {
        bool hitOrbitEnd = (m + 1u >= u.orbitLength && u.orbitLength > 1u);
        bool glitched = false;
        if (dz.e > -60) {
          glitched = fullMag2 < dot(dzFloat, dzFloat);
        } else if (dot(Z, Z) < 1e-35f) {
          glitched = true;
        }
        if (hitOrbitEnd || glitched) {
          dz = (dz.e > -60) ? fe2FromFloat2(fullZ) : fe2Add(fe2FromFloat2(Z), dz);
          m = 0u;
          Z = refOrbit[0];
        }
      }

      FloatExp2 twoZdz = fe2MulFloat2(dz, 2.0f * Z);
      FloatExp2 dz2 = fe2Sqr(dz);
      dz = fe2Add(fe2Add(twoZdz, dz2), dc);
      m++;
      if (m >= u.orbitLength) {
        m = 0u;
      }
    }
    return float2(-1.0f, -1.0f);
  }

  // Julia scaled perturbation
  FloatExp2 dz = dc;
  uint m = 0u;
  for (uint n = 0u; n < u.maxIterations && m < u.orbitLength; n++) {
    float2 Z = refOrbit[m];
    float2 fullZ = Z + fe2ToFloat2(dz);
    float fullMag2 = dot(fullZ, fullZ);
    if (fullMag2 > 16.0f) {
      return computeSmoothEscape(n, fullMag2);
    }

    if (m + 1u >= u.orbitLength) {
      float2 z = fullZ;
      for (uint k = n; k < u.maxIterations; k++) {
        float mag2 = dot(z, z);
        if (mag2 > 16.0f) {
          return computeSmoothEscape(k, mag2);
        }
        z = float2(z.x * z.x - z.y * z.y + u.juliaRe, 2.0f * z.x * z.y + u.juliaIm);
      }
      return float2(-1.0f, -1.0f);
    }

    FloatExp2 twoZdz = fe2MulFloat2(dz, 2.0f * Z);
    FloatExp2 dz2 = fe2Sqr(dz);
    dz = fe2Add(twoZdz, dz2);
    m++;
  }

  return float2(-1.0f, -1.0f);
}

// ============================================================================
// Pass 2: Lightweight Colour Mapping + Instant Affine Preview Transform
// ============================================================================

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

fragment float4 fractalColorFragment(
  VertexOut in [[stage_in]],
  texture2d<float, access::read> escapeField [[texture(0)]],
  constant ColorUniforms &u [[buffer(0)]]
) {
  if (u.hasPreviewTransform == 2u) {
    return float4(u.interiorColor.rgb, 1.0f);
  }

  float2 samplePos = in.position.xy;
  if (u.hasPreviewTransform == 1u) {
    float2 drawCenter = float2(u.drawableWidth, u.drawableHeight) * 0.5f;
    float2 texCenter = float2(float(escapeField.get_width()), float(escapeField.get_height())) * 0.5f;
    samplePos = texCenter + float2(u.previewOffsetX, u.previewOffsetY) + (in.position.xy - drawCenter) * u.previewScale;
    if (samplePos.x < 0.0f || samplePos.y < 0.0f ||
        samplePos.x >= float(escapeField.get_width()) || samplePos.y >= float(escapeField.get_height())) {
      return float4(u.interiorColor.rgb, 1.0f);
    }
  }

  uint2 coord = uint2(samplePos);
  uint2 maxCoord = uint2(escapeField.get_width() - 1u, escapeField.get_height() - 1u);
  float2 field = escapeField.read(min(coord, maxCoord)).rg;

  if (field.x < 0.0f) {
    return float4(u.interiorColor.rgb, 1.0f);
  }

  float nu = (u.isSmoothColoring != 0u) ? field.x : field.y;
  return float4(samplePaletteGradient(nu, u), 1.0f);
}
