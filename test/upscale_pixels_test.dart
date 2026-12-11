import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pikapika/basic/config/upscale_bitmap.dart';

void main() {
  test('jpeg decode keeps an opaque red', () async {
    final src = img.Image(width: 8, height: 8, numChannels: 3);
    for (final pixel in src) {
      pixel
        ..r = 220
        ..g = 30
        ..b = 40;
    }
    final decoded = await straightRgba(img.encodeJpg(src, quality: 95));
    expect(decoded, isNotNull);
    final (width, height, rgba) = decoded!;
    expect(width, 8);
    expect(height, 8);
    expect(rgba[0], greaterThan(180));
    expect(rgba[1], lessThan(80));
    expect(rgba[3], 255);
  });

  test('png roundtrip keeps opaque red', () async {
    final rgba = _solid(8, 8, 220, 30, 40, 255);
    final back = await straightRgba(await pngFromRgba(rgba, 8, 8));
    expect(back, isNotNull);
    final (_, _, out) = back!;
    expect(out[0], greaterThan(180));
    expect(out[1], lessThan(80));
    expect(out[3], 255);
    expect(rgbaUnusable(rgba, out), isFalse);
  });

  test('black or transparent output is rejected', () {
    final src = _solid(4, 4, 220, 30, 40, 255);
    final black = _solid(4, 4, 0, 0, 0, 255);
    final clear = _solid(4, 4, 220, 30, 40, 0);
    expect(rgbaUnusable(src, src), isFalse);
    expect(rgbaUnusable(src, black), isTrue);
    expect(rgbaUnusable(src, clear), isTrue);
  });
}

Uint8List _solid(int width, int height, int r, int g, int b, int a) {
  final rgba = Uint8List(width * height * 4);
  for (var i = 0; i < rgba.length; i += 4) {
    rgba[i] = r;
    rgba[i + 1] = g;
    rgba[i + 2] = b;
    rgba[i + 3] = a;
  }
  return rgba;
}
