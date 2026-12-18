import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:printx/printer/encoder.dart';

int fnv(Uint8List b) {
  var h = 0x811c9dc5;
  for (final x in b) {
    h = ((h ^ x) * 0x01000193) & 0xffffffff;
  }
  return h;
}

void main() {
  // Reference values computed with printx.py (byte-exact with the original app)
  test('blank mono swath', () {
    expect(fnv(blankMono()), 0x0857be55);
  });

  test('mono encoder matches printx.py', () {
    final rows = Uint8List(kRows * kNcol);
    for (var i = 0; i < rows.length; i++) {
      rows[i] = ((i * 2654435761) >> 7) & 1;
    }
    expect(fnv(encodeMono(rows)), 0xbc84fb6b);
  });

  test('colour encoder matches printx.py (both directions)', () {
    final p = Uint8List(3 * kCRows * kCNcol);
    for (var i = 0; i < p.length; i++) {
      p[i] = ((i * 2246822519) >> 9) & 1;
    }
    expect(fnv(encodeColor(p, true)), 0xbf7cfd02);
    expect(fnv(encodeColor(p, false)), 0x14feea4a);
  });

  test('pipeline makes swaths and a preview', () {
    const w = 200, h = 100;
    final rgba = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255);
    for (var y = 20; y < 80; y++) {
      for (var x = 20; x < 180; x++) {
        final i = (y * w + x) * 4;
        rgba[i] = 0;
        rgba[i + 1] = 0;
        rgba[i + 2] = 0;
      }
    }
    final mono = render(RenderJob(rgba, w, h, color: false, widthMm: 50));
    expect(mono.swaths, isNotEmpty);
    expect(mono.swaths.first.length, kMonoSize);
    expect(mono.previewRgba.length, mono.cols * mono.rows * 4);
    final col = render(RenderJob(rgba, w, h, color: true, widthMm: 50));
    expect(col.swaths.length, greaterThanOrEqualTo(2)); // lead + content
    expect(col.swaths.first.length, kColorSize);
  });

  test('A4 kit layout: half-feed steps, density byte', () {
    const w = 100, h = 400;
    final rgba = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 0); // all black
    for (var i = 3; i < rgba.length; i += 4) {
      rgba[i] = 255;
    }
    final hi = render(RenderJob(rgba, w, h, color: false, widthMm: 20, trim: false, kit: 'high'));
    final lo = render(RenderJob(rgba, w, h, color: false, widthMm: 20, trim: false, kit: 'low'));
    expect(hi.extra, 1);
    expect(lo.extra, 0);
    expect(hi.rows, lo.rows);
    expect(hi.swaths.length, (hi.rows - 1) ~/ 84 + 1);
    expect(lo.swaths.length, (lo.rows - 1) ~/ 168 + 1);
    expect(render(RenderJob(rgba, w, h, color: true, widthMm: 20, kit: 'high')).color, isFalse);
  });
}
