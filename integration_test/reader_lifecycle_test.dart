// 用真实的 Rust 和真实的阅读器走一遍：原图先出现，超分后换图，来回滚动不出错。
// 数据放在临时目录，不影响正在使用的数据。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/basic/config/AutoFullScreen.dart';
import 'package:pikapika/basic/config/AutoFullScreenOnForward.dart';
import 'package:pikapika/basic/config/CategoriesColumnCount.dart';
import 'package:pikapika/basic/config/ContentConvert.dart';
import 'package:pikapika/basic/config/DragRegionLock.dart';
import 'package:pikapika/basic/config/FullScreenAction.dart';
import 'package:pikapika/basic/config/GestureSpeed.dart';
import 'package:pikapika/basic/config/IconLoading.dart';
import 'package:pikapika/basic/config/KeyboardController.dart';
import 'package:pikapika/basic/config/NoAnimation.dart';
import 'package:pikapika/basic/config/ImageUpscale.dart';
import 'package:pikapika/basic/config/ReaderBackgroundColor.dart';
import 'package:pikapika/basic/config/ReaderDirection.dart';
import 'package:pikapika/basic/config/ReaderImageGap.dart';
import 'package:pikapika/basic/config/ReaderScrollByScreenPercentage.dart';
import 'package:pikapika/basic/config/ReaderSideInset.dart';
import 'package:pikapika/basic/config/ReaderSliderPosition.dart';
import 'package:pikapika/basic/config/ReaderTwoPageDirection.dart';
import 'package:pikapika/basic/config/ReaderType.dart';
import 'package:pikapika/basic/config/ReaderWheel.dart';
import 'package:pikapika/basic/config/ReaderZoomScale.dart';
import 'package:pikapika/basic/config/ThreeKeepRight.dart';
import 'package:pikapika/basic/config/VolumeController.dart';
import 'package:pikapika/basic/config/VolumeNextChapter.dart';
import 'package:pikapika/basic/config/WebToonScrollMode.dart';
import 'package:pikapika/basic/config/ImageFilter.dart';
import 'package:pikapika/i18.dart';
import 'package:pikapika/screens/components/ImageReader.dart';
import 'package:pikapika/screens/components/Images.dart';
import 'package:pikapika/src/rust/api/simple.dart';
import 'package:pikapika/src/rust/frb_generated.dart';

const _count = 60;

/// 条纹图，每页颜色不同。第三页很矮。
List<int> _page(int index) {
  final height = index == 2 ? 300 : 1400;
  final image = img.Image(width: 1000, height: height);
  for (final p in image) {
    p
      ..r = (p.x ~/ 50) % 2 == 0 ? 230 : 40
      ..g = (index * 40) % 256
      ..b = (p.y ~/ 50) % 2 == 0 ? 200 : 60;
  }
  return img.encodeJpg(image, quality: 80);
}

/// 屏幕上每张图的文件。
List<String> _files(WidgetTester tester) => [
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        ?_path(image.image),
    ];

String? _path(ImageProvider image) => image is ResourceFileImageProvider ? image.path : null;

bool _processed(String path) => !path.contains('/download/');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUpAll(() async {
    await RustLib.init();
    root = await Directory.systemTemp.createTemp('reader-lifecycle');
    await initApplication(dataDir: root.path);
    await loadTranslations();
    final pages = Directory('${root.path}/download/pages')..createSync(recursive: true);
    for (var i = 0; i < _count; i++) {
      File('${pages.path}/$i').writeAsBytesSync(_page(i));
    }
    await method.saveProperty('imageProcessEngine', 'upscale');
    await method.saveProperty('imageUpscaleMode', 'always');
    await method.saveProperty('imageUpscaleType', 'lanczos3');
    await method.saveProperty('imageUpscaleDevice', 'cpu');
    await initAutoFullScreen();
    await initAutoFullScreenOnForward();
    await initCategoriesColumnCount();
    await initContentConvert();
    await initDragRegionLock();
    await initFullScreenAction();
    await initGestureSpeed();
    await initIconLoading();
    await initKeyboardController();
    await initNoAnimation();
    await initImageUpscale();
    await initReaderBackgroundColor();
    await initReaderDirection();
    await initReaderImageGap();
    await initReaderScrollByScreenPercentage();
    await initReaderSideInset();
    await initReaderSliderPosition();
    await initReaderTwoPageDirection();
    await initReaderType();
    await initReaderWheel();
    await initReaderZoomScale();
    await initThreeKeepRight();
    await initVolumeController();
    await initVolumeNextChapter();
    await initWebToonScrollMode();
    await initImageFilter();
  });

  tearDownAll(() async {

    await root.delete(recursive: true);
  });

  /// 等到 `done`，途中每次变化都记下来。
  Future<List<String>> watch(WidgetTester tester, bool Function(List<String> files) done) async {
    final seen = <String>[];
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(seconds: 60)) {
      await tester.pump(const Duration(milliseconds: 16));
      final files = _files(tester);
      final badge = find.text('超分中').evaluate().length;
      final state = files.isEmpty ? '加载' : '${_processed(files.first) ? '结果' : '原图'}${badge > 0 ? '+超分中' : ''}';
      if (seen.isEmpty || seen.last != state) seen.add(state);
      if (done(files)) return seen;
    }
    fail('超时：$seen');
  }

  bool settled(List<String> files) => files.isNotEmpty && files.every(_processed) && find.text('超分中').evaluate().isEmpty;

  Widget reader() => MaterialApp(
        home: Scaffold(
          body: ImageReader(ImageReaderStruct(
            images: [
              for (var i = 0; i < _count; i++)
                ReaderImageInfo('', '$i', 'pages/$i', 1000, i == 2 ? 300 : 1400, 'jpeg', 0),
            ],
            fullScreen: true,
            onFullScreenChange: (_) {},
            onPositionChange: (_) {},
            epNameMap: const {1: '1'},
            epOrder: 1,
            comicTitle: 'test',
            onChangeEp: (_) {},
            onReloadEp: () {},
            onDownload: () {},
          )),
        ),
      );

  for (final type in ReaderType.values) {
    testWidgets('$type', (tester) async {
      await method.saveProperty('readerType', type.toString());
      final gallery0 = '$type'.toLowerCase().contains('gallery');
      await method.saveProperty(
        'readerDirection',
        (gallery0 ? ReaderDirection.LEFT_TO_RIGHT : ReaderDirection.TOP_TO_BOTTOM).toString(),
      );
      await initReaderType();
      await initReaderDirection();
      final before = ProcessInfo.currentRss;
      for (final name in ['upscale', 'pictures']) {
        final folder = Directory('${root.path}/$name');
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      }
      await tester.pumpWidget(reader());
      final stages = await watch(tester, settled);
      // ignore: avoid_print
      print('$type 首次：$stages');
      expect(stages.any((stage) => stage.startsWith('原图')), isTrue, reason: '$stages');
      expect(stages, isNot(contains('原图')));
      expect(stages.last, '结果');
      final start = _files(tester).first;

      // 往后翻再回来。
      final size = tester.getSize(find.byType(MaterialApp));
      final center = Offset(size.width / 2, size.height / 2);
      var peak = 0;
      final gallery = '$type'.toLowerCase().contains('gallery');
      for (var i = 0; i < 24; i++) {
        await tester.flingFrom(center, gallery ? const Offset(-300, 0) : const Offset(0, -500), 2500);
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        if (ProcessInfo.currentRss > peak) peak = ProcessInfo.currentRss;
        expect(tester.takeException(), isNull);
      }
      await watch(tester, settled);
      expect(_files(tester), isNot(contains(start)));
      final cache = PaintingBinding.instance.imageCache;
      // ignore: avoid_print
      print('$type 内存：${before >> 20} -> 最高 ${peak >> 20} MB，解码缓存 ${cache.currentSizeBytes >> 20} MB，在用 ${cache.liveImageCount} 张');
      expect(cache.liveImageCount, lessThan(14));

      // 重新打开：处理过的一步显示。
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(reader());
      final again = await watch(tester, settled);
      // ignore: avoid_print
      print('$type 再次：$again');
      expect(again, isNot(contains(startsWith('原图'))));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
