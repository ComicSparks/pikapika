import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 解码成直通 alpha 的 RGBA。多帧返回空列表，调用方继续用原图。
Future<(int, int, Uint8List)?> straightRgba(Uint8List encoded) {
  return Isolate.run(() {
    final decoder = img.findDecoderForData(encoded);
    if (decoder == null || decoder.startDecode(encoded) == null) return null;
    if (decoder.numFrames() != 1) return (0, 0, Uint8List(0));
    final image = decoder.decodeFrame(0);
    if (image == null) return null;
    final rgba = image.getBytes(order: img.ChannelOrder.rgba, alpha: 255);
    if (rgba.length != image.width * image.height * 4) return null;
    return (image.width, image.height, rgba);
  });
}

Future<Uint8List> pngFromRgba(Uint8List rgba, int width, int height) {
  return Isolate.run(() {
    final tight = Uint8List.fromList(rgba);
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: tight.buffer,
      numChannels: 4,
    );
    return img.encodePng(
      image,
      singleFrame: true,
      level: 1,
      filter: img.PngFilter.none,
    );
  });
}

/// 原图有内容，结果却接近全黑或全透明。这种结果不能拿去显示。
bool rgbaUnusable(Uint8List src, Uint8List out) {
  final source = _sample(src);
  final result = _sample(out);
  if (source.alpha > 200 && result.alpha < 16) return true;
  if (source.rgb > 12 && result.rgb < 4) return true;
  return false;
}

({int rgb, int alpha}) _sample(Uint8List rgba) {
  final pixels = rgba.length ~/ 4;
  if (pixels == 0) return (rgb: 0, alpha: 0);
  final step = pixels < 64 ? 1 : pixels ~/ 64;
  var rgb = 0;
  var alpha = 0;
  var count = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4 * step) {
    rgb += rgba[i] + rgba[i + 1] + rgba[i + 2];
    alpha += rgba[i + 3];
    count++;
  }
  if (count == 0) return (rgb: 0, alpha: 0);
  return (rgb: rgb ~/ count, alpha: alpha ~/ count);
}
