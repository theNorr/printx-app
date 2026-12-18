// Print X swath encoders and image pipeline.
//
// Port of printx.c from printx-printer-app, byte-identical to printx.py (the reference
// implementation verified against the original app's traffic). Format:
// https://github.com/theNorr/printx-liberated/blob/main/docs/image-format.md

import 'dart:math' as math;
import 'dart:typed_data';

const int kNcol = 1549; // mono: printable columns
const int kRows = 168; // mono: nozzle rows per swath (12.5 mm)
const int kBlocks = 21700;
const int kMonoSize = kBlocks * 9; // 195300 bytes

const int kCNcol = 1564; // colour: columns incl. lead
const int kCRows = 98; // colour: nozzle rows per colour
const int kCLead = 16;
const int kCWidth = 1520; // colour: printable columns
const int kColorSize = kCNcol * 14 * 9; // 197064 bytes

const double kHdpi = 214.0; // columns per inch along the sweep
const double kVdpiMono = 341.4; // rows per inch, mono
const double kVdpiColor = 305.0; // rows per inch, colour
const double kMaxMm = 180.0;

// A4 kit (captured from the PrinterX app): the kit feeds the paper itself. Rows are at the
// nozzle pitch (1/300"), columns ~218/inch. Low density: one feed (168 rows) per swath,
// high: half a feed (84 rows), so every line is printed by two passes. Mono only.
const double kKitHdpi = 218.0;
const double kKitVdpi = 300.0;
const Map<String, int> kKitStep = {'low': 168, 'high': 84};

const List<int> _order = [0, 3, 1, 4, 2, 5, 6, 9, 7, 10, 8, 11];
const List<int> _gbyte = [0, 1, 4, 5];
const List<int> _k0 = [7, 4, 1]; // Y, M, C

/// An 8-bit image, 1 (gray) or 3 (RGB) channels, white = 255.
class PxImage {
  final int width, height, channels;
  final Uint8List pixels;

  PxImage(this.width, this.height, this.channels, [Uint8List? px])
      : pixels = px ?? (Uint8List(width * height * channels)..fillRange(0, width * height * channels, 255));

  /// From RGBA bytes (alpha composited on white).
  factory PxImage.fromRgba(Uint8List rgba, int width, int height, {bool gray = false}) {
    final ch = gray ? 1 : 3;
    final out = Uint8List(width * height * ch);
    for (var i = 0, o = 0; i < width * height; i++) {
      final a = rgba[i * 4 + 3];
      int c(int v) => (v * a + 255 * (255 - a)) ~/ 255;
      final r = c(rgba[i * 4]), g = c(rgba[i * 4 + 1]), b = c(rgba[i * 4 + 2]);
      if (gray) {
        out[o++] = (r * 299 + g * 587 + b * 114 + 500) ~/ 1000;
      } else {
        out[o++] = r;
        out[o++] = g;
        out[o++] = b;
      }
    }
    return PxImage(width, height, ch, out);
  }

  int luma(int x, int y) {
    final i = (y * width + x) * channels;
    if (channels == 1) return pixels[i];
    return (pixels[i] * 299 + pixels[i + 1] * 587 + pixels[i + 2] * 114) ~/ 1000;
  }

  PxImage convert(int ch) {
    if (ch == channels) return this;
    final out = PxImage(width, height, ch);
    for (var i = 0; i < width * height; i++) {
      if (ch == 1) {
        final s = i * 3;
        out.pixels[i] = (pixels[s] * 299 + pixels[s + 1] * 587 + pixels[s + 2] * 114 + 500) ~/ 1000;
      } else {
        final v = pixels[i];
        out.pixels[i * 3] = v;
        out.pixels[i * 3 + 1] = v;
        out.pixels[i * 3 + 2] = v;
      }
    }
    return out;
  }

  /// Crop white margins; null if the image is empty.
  PxImage? trim([int threshold = 245]) {
    var x0 = width, y0 = height, x1 = -1, y1 = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (luma(x, y) < threshold) {
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < 0) return null;
    final w = x1 - x0 + 1, h = y1 - y0 + 1;
    final out = PxImage(w, h, channels);
    for (var y = 0; y < h; y++) {
      final src = ((y + y0) * width + x0) * channels;
      out.pixels.setRange(y * w * channels, (y + 1) * w * channels, pixels, src);
    }
    return out;
  }

  /// Area-average resampling (correct for up- and down-scaling).
  PxImage scale(int w, int h) {
    final src = Float32List(pixels.length);
    for (var i = 0; i < pixels.length; i++) {
      src[i] = pixels[i].toDouble();
    }
    final tmp = Float32List(w * height * channels);
    _resample(src, width, height, w, height, tmp, horizontal: true);
    final dst = Float32List(w * h * channels);
    _resample(tmp, w, height, w, h, dst, horizontal: false);
    final out = PxImage(w, h, channels);
    for (var i = 0; i < dst.length; i++) {
      out.pixels[i] = (dst[i] + 0.5).clamp(0, 255).toInt();
    }
    return out;
  }

  /// Resample along one axis. Source is wIn x hIn, destination wOut x hOut; exactly one
  /// of the two dimensions differs.
  void _resample(Float32List src, int wIn, int hIn, int wOut, int hOut, Float32List dst,
      {required bool horizontal}) {
    final nIn = horizontal ? wIn : hIn, nOut = horizontal ? wOut : hOut;
    final other = horizontal ? hIn : wIn;
    final s = nIn / nOut;
    for (var o = 0; o < nOut; o++) {
      final a = o * s, b = (o + 1) * s;
      final ia = a.floor(), ib = math.min(b.ceil(), nIn);
      final weights = <double>[];
      for (var i = ia; i < ib; i++) {
        weights.add(math.max(0.0, math.min(b, i + 1.0) - math.max(a, i.toDouble())));
      }
      var wsum = 0.0;
      for (final w in weights) {
        wsum += w;
      }
      for (var t = 0; t < other; t++) {
        for (var c = 0; c < channels; c++) {
          var sum = 0.0;
          for (var i = ia; i < ib; i++) {
            final idx = horizontal ? (t * wIn + i) : (i * wIn + t);
            sum += weights[i - ia] * src[idx * channels + c];
          }
          final didx = horizontal ? (t * wOut + o) : (o * wOut + t);
          dst[didx * channels + c] = wsum > 0 ? sum / wsum : 255;
        }
      }
    }
  }

  /// Floyd-Steinberg on one channel; 1 = ink.
  Uint8List dither(int channel, {bool enabled = true}) {
    final out = Uint8List(width * height);
    if (!enabled) {
      for (var i = 0; i < width * height; i++) {
        out[i] = pixels[i * channels + channel] < 128 ? 1 : 0;
      }
      return out;
    }
    var cur = Float32List(width + 2), nxt = Float32List(width + 2);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final v = pixels[(y * width + x) * channels + channel] + cur[x + 1];
        final q = v < 128 ? 0.0 : 255.0;
        final e = v - q;
        out[y * width + x] = q == 0 ? 1 : 0;
        cur[x + 2] += e * 7 / 16;
        nxt[x] += e * 3 / 16;
        nxt[x + 1] += e * 5 / 16;
        nxt[x + 2] += e * 1 / 16;
      }
      final t = cur;
      cur = nxt;
      nxt = t;
      nxt.fillRange(0, nxt.length, 0);
    }
    return out;
  }
}

// ---------------------------------------------------------------- swath encoders

Uint8List blankMono() {
  final out = Uint8List(kMonoSize);
  for (var i = 0; i < kBlocks; i++) {
    out.fillRange(i * 9, i * 9 + 8, 7);
  }
  return out;
}

/// rows: kRows x kNcol, 1 = ink.
Uint8List encodeMono(Uint8List rows) {
  final out = blankMono();
  final fire = List<int>.filled(12, 0);
  for (var c = 0; c < kNcol; c++) {
    for (var k = 0; k < 14; k++) {
      var any = 0;
      for (var n = 0; n < 12; n++) {
        final f = rows[(n * 14 + k) * kNcol + c] != 0 ? 1 : 0;
        fire[_order[n]] = f;
        any |= f;
      }
      if (any == 0) continue;
      final b = (1 + c * 14 + (13 - k)) * 9;
      for (var g = 0; g < 4; g++) {
        var v = 7;
        for (var bit = 0; bit < 3; bit++) {
          if (fire[g * 3 + bit] != 0) v &= ~(1 << bit);
        }
        out[b + _gbyte[g]] = v;
      }
      final lo = fire[0] | fire[1] | fire[2] | fire[3] | fire[4] | fire[5];
      final hi = fire[6] | fire[7] | fire[8] | fire[9] | fire[10] | fire[11];
      if (lo != 0) {
        out[b + 5] |= 8;
        out[b + 6] |= 8;
        out[b + 7] |= 8;
      }
      out[b + 8] = hi != 0 ? 0x10 : 0;
    }
  }
  return out;
}

/// planes: 3 x kCRows x kCNcol (Y, M, C), 1 = ink.
Uint8List encodeColor(Uint8List planes, bool forward) {
  final out = Uint8List(kColorSize);
  for (var i = 0; i < kCNcol * 14; i++) {
    out.fillRange(i * 9, i * 9 + 8, 7);
  }
  for (var bit = 0; bit < 3; bit++) {
    for (var n = 0; n < kCRows; n++) {
      final by = (n + 7) ~/ 14, k = (_k0[bit] + 5 * n) % 14;
      final row = (bit * kCRows + n) * kCNcol;
      for (var c = 0; c < kCNcol; c++) {
        final src = forward ? c : kCNcol - 1 - c;
        if (planes[row + src] != 0) out[(c * 14 + k) * 9 + by] &= ~(1 << bit);
      }
    }
  }
  for (var i = 0; i < kCNcol * 14; i++) {
    final b = i * 9;
    var f3 = false, f4 = false;
    for (var by = 0; by < 8; by++) {
      if ((out[b + by] & 7) != 7) {
        f4 = true;
        if (by < 4) f3 = true;
      }
    }
    if (f3) {
      out[b + 5] |= 8;
      out[b + 6] |= 8;
      out[b + 7] |= 8;
    }
    out[b + 8] = f4 ? 16 : 0;
  }
  return out;
}

Uint8List blankColor() => encodeColor(Uint8List(3 * kCRows * kCNcol), true);

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ---------------------------------------------------------------- pipeline

class RenderResult {
  final List<Uint8List> swaths;
  final bool color;
  final int cols, rows; // printer pixels
  final double widthMm, heightMm;
  final Uint8List previewRgba; // cols x rows, what the printer will put on paper
  final String? kit; // null = handheld, else A4 kit density 'high' | 'low'
  final double hdpi, vdpi; // pixel size of the preview

  RenderResult(this.swaths, this.color, this.cols, this.rows, this.widthMm, this.heightMm, this.previewRgba,
      {this.kit, this.hdpi = kHdpi, this.vdpi = kVdpiMono});

  /// Last byte of the swath header: A4 kit density (0 = handheld or low, 1 = high).
  int get extra => kit == 'high' ? 1 : 0;
}

class RenderJob {
  final Uint8List rgba;
  final int width, height;
  final bool color;
  final double widthMm;
  final bool trim;
  final bool dither;
  final String? kit; // null = handheld, else A4 kit density 'high' | 'low'

  RenderJob(this.rgba, this.width, this.height,
      {required this.color, required this.widthMm, this.trim = true, this.dither = true, this.kit});
}

/// Full pipeline: RGBA image -> printer swaths + preview. Run it in an isolate.
RenderResult render(RenderJob job) {
  final color = job.color && job.kit == null; // the A4 kit prints mono only (for now)
  var im = PxImage.fromRgba(job.rgba, job.width, job.height, gray: !color);
  if (job.trim) {
    final t = im.trim();
    if (t == null) {
      return RenderResult([], color, 0, 0, 0, 0, Uint8List(0), kit: job.kit);
    }
    // keep the physical scale: trimmed part gets its share of the requested width
    final mm = job.widthMm * t.width / im.width;
    im = t;
    return job.kit != null
        ? _encodeKit(im, math.min(mm, kMaxMm), job.dither, job.kit!)
        : _encode(im, color, math.min(mm, kMaxMm), job.dither);
  }
  return job.kit != null
      ? _encodeKit(im, math.min(job.widthMm, kMaxMm), job.dither, job.kit!)
      : _encode(im, color, math.min(job.widthMm, kMaxMm), job.dither);
}

/// A4 kit: swath n holds raster rows n*step .. n*step+167, like the PrinterX app.
RenderResult _encodeKit(PxImage im, double widthMm, bool dither, String density) {
  final cols = (widthMm / 25.4 * kKitHdpi).round().clamp(1, kNcol);
  final rows = math.max(1, (im.height * cols / im.width * kKitVdpi / kKitHdpi).round());
  final sc = (im.channels == 1 ? im : im.convert(1)).scale(cols, rows);
  final ink = sc.dither(0, enabled: dither);
  final preview = Uint8List(cols * rows * 4);
  for (var i = 0; i < cols * rows; i++) {
    final v = ink[i] != 0 ? 0 : 255;
    preview[i * 4] = v;
    preview[i * 4 + 1] = v;
    preview[i * 4 + 2] = v;
    preview[i * 4 + 3] = 255;
  }
  final step = kKitStep[density] ?? 84;
  final nsw = (rows - 1) ~/ step + 1;
  final swaths = <Uint8List>[];
  final buf = Uint8List(kRows * kNcol);
  for (var s = 0; s < nsw; s++) {
    final flip = s % 2 == 0; // bidirectional: even swaths are mirrored
    buf.fillRange(0, buf.length, 0);
    for (var r = 0; r < kRows; r++) {
      final y = s * step + r;
      if (y >= rows) break;
      for (var x = 0; x < cols; x++) {
        if (ink[y * cols + x] != 0) buf[r * kNcol + (flip ? kNcol - 1 - x : x)] = 1;
      }
    }
    swaths.add(encodeMono(buf));
  }
  return RenderResult(swaths, false, cols, rows, cols / kKitHdpi * 25.4, rows / kKitVdpi * 25.4, preview,
      kit: density, hdpi: kKitHdpi, vdpi: kKitVdpi);
}

RenderResult _encode(PxImage im, bool color, double widthMm, bool dither) {
  final maxCols = color ? kCWidth : kNcol;
  final vdpi = color ? kVdpiColor : kVdpiMono;
  final cols = (widthMm / 25.4 * kHdpi).round().clamp(1, maxCols);
  final rows = math.max(1, (im.height * cols / im.width * vdpi / kHdpi).round());
  final sc = im.scale(cols, rows);
  final realMm = cols / kHdpi * 25.4, heightMm = rows / vdpi * 25.4;
  final preview = Uint8List(cols * rows * 4);
  final swaths = <Uint8List>[];

  if (!color) {
    final ink = sc.dither(0, enabled: dither);
    for (var i = 0; i < cols * rows; i++) {
      final v = ink[i] != 0 ? 0 : 255;
      preview[i * 4] = v;
      preview[i * 4 + 1] = v;
      preview[i * 4 + 2] = v;
      preview[i * 4 + 3] = 255;
    }
    final nsw = (rows + kRows - 1) ~/ kRows;
    final buf = Uint8List(kRows * kNcol);
    for (var s = 0; s < nsw; s++) {
      final flip = s % 2 == 0; // bidirectional: even swaths are mirrored
      buf.fillRange(0, buf.length, 0);
      for (var r = 0; r < kRows; r++) {
        final y = s * kRows + r;
        if (y >= rows) break;
        for (var x = 0; x < cols; x++) {
          if (ink[y * cols + x] != 0) buf[r * kNcol + (flip ? kNcol - 1 - x : x)] = 1;
        }
      }
      swaths.add(encodeMono(buf));
    }
    final blank = blankMono();
    while (swaths.length > 1 && _same(swaths.last, blank)) {
      swaths.removeLast();
    }
  } else {
    // Y from blue, M from green, C from red
    final ink = [sc.dither(2, enabled: dither), sc.dither(1, enabled: dither), sc.dither(0, enabled: dither)];
    for (var i = 0; i < cols * rows; i++) {
      preview[i * 4] = ink[2][i] != 0 ? 0 : 255; // cyan removes red
      preview[i * 4 + 1] = ink[1][i] != 0 ? 0 : 255;
      preview[i * 4 + 2] = ink[0][i] != 0 ? 0 : 255;
      preview[i * 4 + 3] = 255;
    }
    const off = [0, 7, 14];
    final nsw = (rows + kCRows - 1) ~/ kCRows;
    final planes = Uint8List(3 * kCRows * kCNcol);
    swaths.add(blankColor()); // blank lead swath, like the original app
    for (var s = 0; s < nsw; s++) {
      planes.fillRange(0, planes.length, 0);
      for (var b = 0; b < 3; b++) {
        for (var r = 0; r < kCRows; r++) {
          final y = s * kCRows + r;
          if (y >= rows) break;
          final dst = (b * kCRows + r) * kCNcol + kCLead + off[b];
          planes.setRange(dst, dst + cols, ink[b], y * cols);
        }
      }
      swaths.add(encodeColor(planes, (s + 1) % 2 == 1));
    }
    final blank = blankColor();
    while (swaths.length > 1 && _same(swaths.last, blank)) {
      swaths.removeLast();
    }
  }
  return RenderResult(swaths, color, cols, rows, realMm, heightMm, preview, hdpi: kHdpi, vdpi: vdpi);
}
