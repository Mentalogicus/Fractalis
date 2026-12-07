/**
 * Fractalis Prototype — Interactive Fractal Canvas Renderer
 * Implements the exact equations, coordinate mapping, smooth Nebula gradient,
 * auto-iteration formula, and curated Julia presets from:
 * documentation/specifications/interactive-fractal-explorer.md
 */

(function (global) {
  "use strict";

  const MIN_ZOOM = 0.25;
  const MAX_ZOOM = 1e12;
  const ESCAPE_RADIUS_SQ = 16.0; // R = 4.0 -> |z|^2 > 16.0

  // Curated Julia presets (Section 2)
  const JULIA_PRESETS = [
    { id: "seahorse", name: "Seahorse Spiral", cx: -0.745, cy: 0.186 },
    { id: "rabbit", name: "Douady's Rabbit", cx: -0.123, cy: 0.745 },
    { id: "dendrite", name: "Dendrite", cx: 0.0, cy: 1.0 },
    { id: "san-marco", name: "San Marco", cx: -0.75, cy: 0.0 },
    { id: "siegel-disk", name: "Siegel Disk", cx: -0.391, cy: -0.587 }
  ];

  // Built-in smooth cosmic Nebula gradient (Section 4)
  // Interior: #06040D; Exterior cycle: #0B0915 -> #3D1E7A -> #8B5CF6 -> #38BDF8 -> #F5E9FF -> #0B0915
  const INTERIOR_RGB = [6, 4, 13];
  const NEBULA_STOPS = [
    { t: 0.0, rgb: [11, 9, 21] },      // #0B0915
    { t: 0.24, rgb: [61, 30, 122] },   // #3D1E7A
    { t: 0.5, rgb: [139, 92, 246] },   // #8B5CF6
    { t: 0.74, rgb: [56, 189, 248] },  // #38BDF8
    { t: 0.9, rgb: [245, 233, 255] },  // #F5E9FF
    { t: 1.0, rgb: [11, 9, 21] }       // wrap smoothly back to #0B0915
  ];

  // Precomputed 1024-entry smooth LUT for fast 60fps interactive prototype rendering
  const LUT_SIZE = 1024;
  const NEBULA_LUT = new Uint8ClampedArray(LUT_SIZE * 3);

  function cosineInterp(a, b, f) {
    const mu = (1 - Math.cos(f * Math.PI)) * 0.5;
    return a * (1 - mu) + b * mu;
  }

  for (let i = 0; i < LUT_SIZE; i++) {
    const t = i / LUT_SIZE;
    let stopA = NEBULA_STOPS[0];
    let stopB = NEBULA_STOPS[NEBULA_STOPS.length - 1];
    for (let s = 0; s < NEBULA_STOPS.length - 1; s++) {
      if (t >= NEBULA_STOPS[s].t && t <= NEBULA_STOPS[s + 1].t) {
        stopA = NEBULA_STOPS[s];
        stopB = NEBULA_STOPS[s + 1];
        break;
      }
    }
    const span = Math.max(stopB.t - stopA.t, 1e-6);
    const localT = (t - stopA.t) / span;
    NEBULA_LUT[i * 3] = Math.round(cosineInterp(stopA.rgb[0], stopB.rgb[0], localT));
    NEBULA_LUT[i * 3 + 1] = Math.round(cosineInterp(stopA.rgb[1], stopB.rgb[1], localT));
    NEBULA_LUT[i * 3 + 2] = Math.round(cosineInterp(stopA.rgb[2], stopB.rgb[2], localT));
  }

  /**
   * Auto iterations formula (Section 4):
   * clamp(round(200 + 180 * log10(max(zoom, 1.0))), 200, 5000)
   */
  function computeAutoIterations(zoom) {
    const raw = Math.round(200 + 180 * Math.log10(Math.max(zoom, 1.0)));
    return Math.min(5000, Math.max(200, raw));
  }

  /**
   * ZoomReadout formatter (Section 3.1):
   * 1.0×, 4,280× below 100,000×; scientific notation like 1.4e9× from 100,000× upward
   */
  function formatZoom(zoom) {
    if (zoom >= 100000) {
      const exp = Math.floor(Math.log10(zoom));
      const mantissa = zoom / Math.pow(10, exp);
      return `${mantissa.toFixed(1)}e${exp}\u00D7`;
    }
    if (zoom < 10) {
      return `${zoom.toFixed(1)}\u00D7`;
    }
    if (zoom < 100) {
      return `${zoom.toFixed(1)}\u00D7`;
    }
    return `${Math.round(zoom).toLocaleString("en-US")}\u00D7`;
  }

  /**
   * Format coordinate up to 12 decimal places, trimming trailing noise cleanly
   * while keeping crisp readability at every zoom level.
   */
  function formatCoord(value, zoom) {
    const digits = zoom
      ? Math.min(12, Math.max(4, Math.ceil(Math.log10(Math.max(zoom, 1))) + 3))
      : 6;
    const sign = value < 0 ? "-" : "+";
    return `${sign}${Math.abs(value).toFixed(digits)}`;
  }

  /**
   * Coordinate mapping (Section 4):
   * At zoom == 1.0, shortest viewport axis spans 3.0 units in complex plane (1:1 aspect ratio).
   */
  function screenToComplex(px, py, width, height, centerReal, centerImag, zoom) {
    const minAxis = Math.min(width, height);
    const scale = 3.0 / (zoom * minAxis);
    const re = centerReal + (px - width * 0.5) * scale;
    const im = centerImag - (py - height * 0.5) * scale;
    return { re, im };
  }

  /**
   * Renders a Mandelbrot or Julia frame to an HTMLCanvasElement.
   * Returns elapsed render time in milliseconds.
   */
  function renderFractal(canvas, options) {
    const t0 = performance.now();
    const {
      fractal = "mandelbrot",
      centerReal = -0.5,
      centerImag = 0.0,
      zoom = 1.0,
      maxIterations = 200,
      juliaReal = -0.745,
      juliaImag = 0.186,
      resolutionScale = 1.0
    } = options;

    const cssW = canvas.clientWidth || canvas.width || 640;
    const cssH = canvas.clientHeight || canvas.height || 400;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const targetW = Math.max(64, Math.round(cssW * dpr * resolutionScale));
    const targetH = Math.max(64, Math.round(cssH * dpr * resolutionScale));

    if (canvas.width !== targetW || canvas.height !== targetH) {
      canvas.width = targetW;
      canvas.height = targetH;
    }

    const ctx = canvas.getContext("2d", { alpha: false });
    const img = ctx.createImageData(targetW, targetH);
    const data = img.data;

    const minAxis = Math.min(targetW, targetH);
    const scale = 3.0 / (zoom * minAxis);
    const halfW = targetW * 0.5;
    const halfH = targetH * 0.5;
    const isJulia = fractal === "julia";
    // Cap prototype CPU loop gently during motion while keeping crisp visual detail
    const iterLimit = Math.min(maxIterations, resolutionScale < 1 ? 320 : 1200);
    const invLog2 = 1.0 / Math.LN2;

    let idx = 0;
    for (let py = 0; py < targetH; py++) {
      const y0 = centerImag - (py - halfH) * scale;
      for (let px = 0; px < targetW; px++) {
        const x0 = centerReal + (px - halfW) * scale;

        let zr, zi, cr, ci;
        if (isJulia) {
          zr = x0;
          zi = y0;
          cr = juliaReal;
          ci = juliaImag;
        } else {
          zr = 0.0;
          zi = 0.0;
          cr = x0;
          ci = y0;
        }

        // Fast cardioid / period-2 bulb check for Mandelbrot
        let escaped = false;
        let n = 0;
        let zr2 = zr * zr;
        let zi2 = zi * zi;

        if (!isJulia) {
          const q = (cr - 0.25) * (cr - 0.25) + ci * ci;
          if (q * (q + (cr - 0.25)) <= 0.25 * ci * ci) {
            n = iterLimit;
          } else if ((cr + 1.0) * (cr + 1.0) + ci * ci <= 0.0625) {
            n = iterLimit;
          }
        }

        while (n < iterLimit) {
          if (zr2 + zi2 > ESCAPE_RADIUS_SQ) {
            escaped = true;
            break;
          }
          zi = 2.0 * zr * zi + ci;
          zr = zr2 - zi2 + cr;
          zr2 = zr * zr;
          zi2 = zi * zi;
          n++;
        }

        if (!escaped) {
          data[idx] = INTERIOR_RGB[0];
          data[idx + 1] = INTERIOR_RGB[1];
          data[idx + 2] = INTERIOR_RGB[2];
          data[idx + 3] = 255;
        } else {
          const mod = Math.sqrt(zr2 + zi2);
          const logZn = Math.log(mod) * invLog2;
          const nu = n + 1.0 - Math.log(Math.max(logZn, 1e-6)) * invLog2;
          // Smooth cyclic mapping across the cosmic Nebula gradient
          const normalized = ((nu * 0.032) % 1 + 1) % 1;
          const lutIdx = (Math.floor(normalized * LUT_SIZE) % LUT_SIZE) * 3;
          data[idx] = NEBULA_LUT[lutIdx];
          data[idx + 1] = NEBULA_LUT[lutIdx + 1];
          data[idx + 2] = NEBULA_LUT[lutIdx + 2];
          data[idx + 3] = 255;
        }
        idx += 4;
      }
    }

    ctx.putImageData(img, 0, 0);
    return performance.now() - t0;
  }

  /**
   * Helper to sync slider filled track percentage (--slider-pct)
   */
  function syncSliderFill(inputEl) {
    const min = parseFloat(inputEl.min || "0");
    const max = parseFloat(inputEl.max || "100");
    const val = parseFloat(inputEl.value || "0");
    const pct = ((val - min) / (max - min)) * 100;
    inputEl.style.setProperty("--slider-pct", `${Math.max(0, Math.min(100, pct))}%`);
  }

  /**
   * Format Julia parameter: 3 decimals for slider/preset values, up to 6 decimals
   * when set with higher precision via "Explore Julia here" or Paste.
   */
  function formatJuliaParam(val) {
    const sign = val < 0 ? "-" : "+";
    const abs = Math.abs(val);
    const rounded3 = Math.round(abs * 1000) / 1000;
    if (Math.abs(abs - rounded3) < 1e-6) {
      return `${sign}${abs.toFixed(3)}`;
    }
    return `${sign}${abs.toFixed(6).replace(/0+$/, "").replace(/\.$/, ".000")}`;
  }

  /**
   * Parse coordinates from Fractalis format ("Re: -0.7436, Im: +0.1318, Zoom: 4,280x")
   * or plain pairs ("-0.745, 0.186", "-0.745 0.186", "-0.745 + 0.186i").
   * Returns { re, im } clamped to [-2.0, +2.0], or null if invalid.
   */
  function parseCoordinates(text) {
    if (!text || typeof text !== "string") return null;
    const trimmed = text.trim();
    if (!trimmed) return null;

    let re = NaN;
    let im = NaN;

    // 1. Fractalis labelled format: Re: <num>, Im: <num>
    const reMatch = trimmed.match(/Re\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)/i);
    const imMatch = trimmed.match(/Im\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)/i);
    if (reMatch && imMatch) {
      re = parseFloat(reMatch[1]);
      im = parseFloat(imMatch[1]);
    } else {
      // 2. Complex notation: -0.745 + 0.186i or -0.745-0.186i
      const complexMatch = trimmed.match(
        /^([+-]?\d+(?:\.\d+)?)\s*([+-])\s*(\d+(?:\.\d+)?)\s*i$/i
      );
      if (complexMatch) {
        re = parseFloat(complexMatch[1]);
        im = parseFloat(complexMatch[2] + complexMatch[3]);
      } else {
        // 3. Plain pair separated by comma or whitespace
        const pairMatch = trimmed.match(
          /^([+-]?\d+(?:\.\d+)?)\s*[,\s]\s*([+-]?\d+(?:\.\d+)?)i?$/i
        );
        if (pairMatch) {
          re = parseFloat(pairMatch[1]);
          im = parseFloat(pairMatch[2]);
        }
      }
    }

    if (!Number.isFinite(re) || !Number.isFinite(im)) return null;
    return {
      re: Math.max(-2.0, Math.min(2.0, re)),
      im: Math.max(-2.0, Math.min(2.0, im))
    };
  }

  global.FractalisRenderer = {
    MIN_ZOOM,
    MAX_ZOOM,
    JULIA_PRESETS,
    computeAutoIterations,
    formatZoom,
    formatCoord,
    formatJuliaParam,
    parseCoordinates,
    screenToComplex,
    renderFractal,
    syncSliderFill
  };
})(window);
