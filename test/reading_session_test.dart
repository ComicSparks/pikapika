import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pikapika/basic/config/OnnxModels.dart';
import 'package:pikapika/screens/components/reading_session.dart';
import 'package:pikapika/screens/components/translate_overlay.dart';

late ui.Image _pixels;

/// 用路径做键的假图片。`broken` 里的路径解码失败。
class _Fake extends ImageProvider<_Fake> {
  static final broken = <String>{};
  final String path;

  const _Fake(this.path);

  @override
  Future<_Fake> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Fake key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(
        broken.contains(path)
            ? Future.error('bad image')
            : SynchronousFuture(ImageInfo(image: _pixels.clone())),
      );

  @override
  bool operator ==(Object other) => other is _Fake && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// 每一页的请求都由测试决定什么时候完成。
class _Book {
  final log = <String>[];
  final ended = <String>[];
  final readings = <String, String>{};
  final _waiting = <String, Completer<Object>>{};

  List<PageLoader> pages(int count) => [
        for (var i = 0; i < count; i++)
          PageLoader(
            name: '$i',
            first: (reading) async => await _ask('load $i', reading) as PageFirst,
            process: (reading) async => await _ask('process $i', reading) as String,
            translate: (reading) async => await _ask('translate $i', reading) as String,
            clear: () async => log.add('clear $i'),
            image: _Fake.new,
          ),
      ];

  Future<Object> _ask(String name, String reading) {
    log.add(name);
    readings[name] = reading;
    return (_waiting[name] = Completer()).future;
  }

  List<String> get waiting => _waiting.keys.toList()..sort();

  void done(String name, Object value) => _waiting.remove(name)!.complete(value);

  void fail(String name, String error) => _waiting.remove(name)!.completeError(error);

  void original(int i, {bool pending = true, String overlay = ''}) => done(
        'load $i',
        (path: pending ? 'original $i' : 'final $i', size: const Size(100, 140), pending: pending, overlay: overlay),
      );
}

const _overlay = '{"width":100,"height":140,"blocks":[]}';

void main() {
  late _Book book;
  late bool translate;
  late int processLimit;

  setUpAll(() async => _pixels = await createTestImage(width: 10, height: 14));

  setUp(() {
    book = _Book();
    translate = true;
    processLimit = 1;
    _Fake.broken.clear();
    readingHooks = ReadingHooks(
      end: book.ended.add,
      translateOn: () => translate,
      translateTarget: () => 'zh-CN',
      translateLimit: () => 1,
      processLimit: () => processLimit,
      processLabel: () => '超分中',
      loadFont: () async {},
    );
  });

  Widget view(PageState page) => ReaderPageView(
        page: page,
        fit: BoxFit.contain,
        loading: (context) => const Text('加载'),
        error: (context, error) => Text('失败 $error'),
        image: (context, path) => Text(path),
      );

  Future<void> show(WidgetTester tester, List<PageState> pages) => tester.pumpWidget(
        MaterialApp(home: Column(children: [for (final page in pages) SizedBox(height: 120, child: view(page))])),
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  }

  testWidgets('先原图，再处理后的图，最后译文，提示只有一个', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    expect(find.text('加载'), findsOneWidget);

    book.original(0);
    await settle(tester);
    expect(find.text('original 0'), findsOneWidget);
    expect(find.text('超分中'), findsOneWidget);
    expect(session.pages[0].size, const Size(100, 140));
    expect(book.log, ['load 0', 'process 0']);

    book.done('process 0', 'final 0');
    await settle(tester);
    expect(find.text('final 0'), findsOneWidget);
    expect(find.text('超分中'), findsNothing);
    expect(find.text(onnxText('translating')), findsOneWidget);

    book.done('translate 0', _overlay);
    await settle(tester);
    expect(find.text(onnxText('translating')), findsNothing);
    expect(find.byType(TranslateOverlay), findsOneWidget);
    expect(book.log, ['load 0', 'process 0', 'translate 0']);
    session.close();
  });

  testWidgets('已经有缓存时一步显示，不再处理和翻译', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0, pending: false, overlay: _overlay);
    await settle(tester);
    expect(find.text('final 0'), findsOneWidget);
    expect(find.byType(TranslateOverlay), findsOneWidget);
    expect(book.log, ['load 0']);
    session.close();
  });

  testWidgets('回到看过的页时，第一帧就是最终结果', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0, pending: false, overlay: _overlay);
    await settle(tester);
    await show(tester, []);
    await settle(tester);
    await show(tester, session.pages);
    expect(find.text('final 0'), findsOneWidget);
    expect(find.byType(TranslateOverlay), findsOneWidget);
    expect(book.log, ['load 0']);
    session.close();
  });

  testWidgets('处理失败时留着原图，不翻译，点一下重试', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0);
    await settle(tester);
    book.fail('process 0', '内存不足');
    await settle(tester);
    expect(find.text('original 0'), findsOneWidget);
    expect(find.text('内存不足'), findsOneWidget);
    expect(book.log, ['load 0', 'process 0']);

    await tester.tap(find.text('内存不足'));
    await settle(tester);
    expect(find.text('超分中'), findsOneWidget);
    expect(book.log, ['load 0', 'process 0', 'process 0']);
    session.close();
  });

  testWidgets('翻译失败时留着图，点一下重试', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0, pending: false);
    await settle(tester);
    book.fail('translate 0', '密钥无效');
    await settle(tester);
    expect(find.text('final 0'), findsOneWidget);
    await tester.tap(find.text('密钥无效'));
    await settle(tester);
    expect(find.text(onnxText('translating')), findsOneWidget);
    expect(book.log, ['load 0', 'translate 0', 'translate 0']);
    session.close();
  });

  testWidgets('原图失败时整页提示，可以重试', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.fail('load 0', '网络错误');
    await settle(tester);
    expect(find.text('失败 网络错误'), findsOneWidget);
    session.pages[0].retry();
    await settle(tester);
    expect(find.text('加载'), findsOneWidget);
    expect(book.log, ['load 0', 'load 0']);
    session.close();
  });

  testWidgets('处理后的图打不开时换回原图', (tester) async {
    _Fake.broken.add('final 0');
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0);
    await settle(tester);
    book.done('process 0', 'final 0');
    await settle(tester);
    expect(find.text('original 0'), findsOneWidget);
    expect(find.text('bad image'), findsOneWidget);
    expect(book.log, ['load 0', 'process 0']);
    session.close();
  });

  testWidgets('只下载附近几页，同时两张', (tester) async {
    final session = ReadingSession(book.pages(100));
    await settle(tester);
    expect(book.waiting, ['load 0', 'load 1']);
    for (var i = 0; i < 4; i++) {
      book.original(i, pending: false, overlay: _overlay);
      await settle(tester);
    }
    expect(book.log, ['load 0', 'load 1', 'load 2', 'load 3']);
    session.close();
  });

  testWidgets('滚远后结束旧的请求，新位置马上开始', (tester) async {
    final session = ReadingSession(book.pages(100));
    await settle(tester);
    session.current = 50;
    await settle(tester);
    expect(book.ended, [book.readings['load 0'], book.readings['load 1']]);
    expect(book.waiting, ['load 0', 'load 1', 'load 50', 'load 51']);
    // 被结束的请求不算出错，回来时重新取。
    book.fail('load 0', 'reading-ended');
    book.fail('load 1', 'reading-ended');
    await settle(tester);
    session.current = 0;
    await settle(tester);
    expect(book.log.where((name) => name == 'load 0').length, 2);
    session.close();
    expect(book.ended.last, session.id);
  });

  testWidgets('滚远后没有开始的处理不再开始', (tester) async {
    final session = ReadingSession(book.pages(100));
    await settle(tester);
    book.original(0);
    book.original(1);
    await settle(tester);
    expect(book.waiting.where((name) => name.startsWith('process')), ['process 0']);
    session.current = 50;
    await settle(tester);
    book.done('process 0', 'final 0');
    await settle(tester);
    expect(book.log, isNot(contains('process 1')));
    expect(book.log, isNot(contains('translate 0')));
    session.close();
  });

  testWidgets('换翻译设置后重新要译文，图留在屏幕上', (tester) async {
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0, pending: false, overlay: _overlay);
    await settle(tester);
    clearTranslatedPages();
    await settle(tester);
    expect(find.text('final 0'), findsOneWidget);
    expect(find.byType(TranslateOverlay), findsNothing);
    expect(book.log, ['load 0', 'translate 0']);
    translate = false;
    clearTranslatedPages();
    await settle(tester);
    expect(find.text(onnxText('translating')), findsNothing);
    session.close();
  });

  testWidgets('换处理设置后重新取图，旧结果不再使用', (tester) async {
    translate = false;
    final session = ReadingSession(book.pages(1));
    await show(tester, session.pages);
    book.original(0);
    await settle(tester);
    final old = book._waiting.remove('process 0')!;
    resetReadingImages();
    await settle(tester);
    old.complete('old 0');
    await settle(tester);
    expect(find.text('original 0'), findsOneWidget);
    book.original(0, pending: false);
    await settle(tester);
    expect(find.text('final 0'), findsOneWidget);
    session.close();
  });

  testWidgets('阅读期间限制解码缓存，离开后恢复', (tester) async {
    final cache = PaintingBinding.instance.imageCache;
    final before = cache.maximumSizeBytes;
    final first = ReadingSession(book.pages(1));
    final second = ReadingSession(book.pages(1));
    expect(cache.maximumSizeBytes, lessThan(before));
    first.close();
    expect(cache.maximumSizeBytes, lessThan(before));
    second.close();
    expect(cache.maximumSizeBytes, before);
  });
}
