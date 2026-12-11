import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:pikapika/basic/config/upscale_bitmap.dart';
import 'package:pikapika/src/rust/api/upscale.dart';
import 'package:pikapika/src/rust/frb_generated.dart';

const _size = 32;
const _factor = 2;

const _methods = <(String, String)>[
  ('lanczos3', ''),
  ('fsr1', '0.2'),
  ('anime4k', 's'),
  ('anime4k', 'm'),
  ('anime4k', 'restore_s'),
  ('acnet', ''),
  ('artcnn', 'c4f16'),
  ('artcnn', 'c4f32'),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());

  testWidgets('upscale keeps colour and alpha on every device', (tester) async {
    final failures = <String>[];
    await tester.runAsync(() async {
      final gpus = await listUpscaleGpus();
      // ignore: avoid_print
      print('GPUs: ${gpus.map((g) => '${g.name} (${g.backend}, ${g.kind})').join('; ')}');
      final encoded = img.encodeJpg(_pattern(), quality: 95);
      final decoded = await straightRgba(encoded);
      expect(decoded, isNotNull);
      final (width, height, rgba) = decoded!;
      final devices = <(String, UpscaleGpu?)>[
        ('cpu', null),
        for (final gpu in gpus) ('gpu', gpu),
      ];
      for (final (device, gpu) in devices) {
        final label = gpu == null ? 'CPU' : 'GPU ${gpu.name} (${gpu.backend})';
        for (final (method, param) in _methods) {
          final name = '$label $method${param.isEmpty ? '' : ' $param'}';
          try {
            final out = await upscaleRgba(
              rgba: rgba,
              width: width,
              height: height,
              targetWidth: width * _factor,
              targetHeight: height * _factor,
              method: method,
              param: param,
              device: device,
              gpuVendor: gpu?.vendor ?? 0,
              gpuDevice: gpu?.device ?? 0,
              gpuName: gpu?.name ?? '',
              gpuBackend: gpu?.backend ?? '',
            );
            final raw = _check(out.rgba, out.width, out.height);
            final shown = await _displayed(out.rgba, out.width, out.height);
            final screen = _check(shown, out.width, out.height);
            // ignore: avoid_print
            print('$name: rust $raw / displayed $screen');
            if (raw != null) failures.add('$name rust: $raw');
            if (screen != null) failures.add('$name displayed: $screen');
          } catch (err) {
            failures.add('$name threw: $err');
          }
        }
      }
    });
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('a comic-sized page finishes in time on the CPU', (tester) async {
    await tester.runAsync(() async {
      const width = 720;
      const height = 1024;
      final rgba = Uint8List(width * height * 4);
      for (var i = 0; i < rgba.length; i += 4) {
        final x = (i ~/ 4) % width;
        rgba[i] = x < width ~/ 2 ? 220 : 30;
        rgba[i + 1] = 60;
        rgba[i + 2] = x < width ~/ 2 ? 40 : 220;
        rgba[i + 3] = 255;
      }
      for (final (method, param) in const [('lanczos3', ''), ('artcnn', 'c4f16')]) {
        final watch = Stopwatch()..start();
        final out = await upscaleRgba(
          rgba: rgba,
          width: width,
          height: height,
          targetWidth: width * 2,
          targetHeight: height * 2,
          method: method,
          param: param,
          device: 'cpu',
          gpuVendor: 0,
          gpuDevice: 0,
          gpuName: '',
          gpuBackend: '',
        );
        watch.stop();
        // ignore: avoid_print
        print('CPU $method ${width}x$height -> ${out.width}x${out.height}: ${watch.elapsedMilliseconds} ms');
        expect(out.rgba.length, out.width * out.height * 4);
      }
    });
  });
}

/// 左半红、右半蓝，四角之外不透明。
img.Image _pattern() {
  final image = img.Image(width: _size, height: _size, numChannels: 3);
  for (final p in image) {
    if (p.x < _size ~/ 2) {
      p
        ..r = 220
        ..g = 30
        ..b = 40;
    } else {
      p
        ..r = 30
        ..g = 60
        ..b = 220;
    }
  }
  return image;
}

String? _check(Uint8List rgba, int width, int height) {
  if (width != _size * _factor || height != _size * _factor) {
    return 'size ${width}x$height';
  }
  if (rgba.length != width * height * 4) return 'length ${rgba.length}';
  final left = _pixel(rgba, width, width ~/ 4, height ~/ 2);
  final right = _pixel(rgba, width, width * 3 ~/ 4, height ~/ 2);
  if (left[3] < 250 || right[3] < 250) return 'alpha left $left right $right';
  if (!(left[0] > 150 && left[0] > left[2] + 80)) return 'left not red $left';
  if (!(right[2] > 150 && right[2] > right[0] + 80)) return 'right not blue $right';
  return null;
}

List<int> _pixel(Uint8List rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return rgba.sublist(i, i + 4);
}

/// 走和阅读器一样的显示路径：编成 PNG，再由 Flutter 解码。
Future<Uint8List> _displayed(Uint8List rgba, int width, int height) async {
  final codec = await ui.instantiateImageCodec(await pngFromRgba(rgba, width, height));
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  frame.image.dispose();
  codec.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
