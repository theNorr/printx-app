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
}
