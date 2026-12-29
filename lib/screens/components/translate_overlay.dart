import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../basic/config/OnnxModels.dart';
import 'Images.dart';

/// 一次阅读。打开一章建一个，关闭或切换章节时 `close`，还在排队的加工和翻译随之放弃。
class ReadingSession {
  static int _count = 0;

  /// 每次都不同，旧章节晚一点关闭时不会影响新章节。
  final String id = '${DateTime.now().microsecondsSinceEpoch}-${_count++}';
  final Map<String, int> _order;
  int _current;
  bool _closed = false;

  ReadingSession(List<String> pages, {int current = 0})
      : _order = {for (var i = 0; i < pages.length; i++) pages[i]: i},
        _current = current;

  bool get closed => _closed;

  /// 当前看到第几页。翻译只做附近的页。
  set current(int value) {
    if (value == _current) return;
    _current = value;
    _TranslateQueue.instance.next();
  }

  /// 越小越先翻译。null 表示已经离开，暂时不翻译。
  int? _rank(String page) {
    final index = _order[page];
    if (index == null) return 0;
    final distance = index - _current;
    if (distance < -1 || distance > 3) return null;
    return distance < 0 ? 4 : distance;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _TranslateQueue.instance.drop(this);
    endReading(id);
  }
}

/// 让阅读器里的图片找到当前的阅读。
class ReadingScope extends InheritedWidget {
  final ReadingSession session;

  const ReadingScope({required this.session, required super.child, super.key});

  static ReadingSession? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReadingScope>()?.session;

  @override
  bool updateShouldNotify(ReadingScope oldWidget) => session != oldWidget.session;
}

/// 阅读已经结束，不是出错，不用提示。
bool isReadingEnded(Object error) => '$error'.contains('reading-ended');

/// 取图。共用的请求可能属于已经关闭的那一次阅读，这时自己重新取。
Future<T> fetchForReading<T>(ReadingSession? session, Future<T> Function() fetch) async {
  while (true) {
    try {
      return await fetch();
    } catch (err) {
      if (!isReadingEnded(err) || session == null || session.closed) rethrow;
    }
  }
}

class _Block {
  final Rect text;
  final Rect? bubble;
  final String translation;
  final Rect? patchArea;
  final ui.Image? patch;

  _Block(this.text, this.bubble, this.translation, this.patchArea, this.patch);
}

/// 画在固定位置的一段文字。
typedef _Placed = ({TextPainter text, Offset at});

/// 一页的译文，坐标是原图像素。
class _TranslatedPage {
  final Size size;
  final String target;
  final List<_Block> blocks;
  String _layoutKey = '';
  List<_Placed> _layout = const [];

  _TranslatedPage(this.size, this.target, this.blocks);

  /// 返回 null 表示被取消。
  static Future<_TranslatedPage?> parse(String text, String target) async {
    final map = jsonDecode(text) as Map<String, dynamic>;
    if (map['cancelled'] == true) return null;
    Rect rect(List<dynamic> box) => Rect.fromLTRB(
          (box[0] as num).toDouble(),
          (box[1] as num).toDouble(),
          (box[2] as num).toDouble(),
          (box[3] as num).toDouble(),
        );
    final blocks = <_Block>[];
    for (final item in map['blocks'] as List<dynamic>) {
      Rect? area;
      ui.Image? patch;
      final saved = item['patch'];
      if (saved != null) {
        final box = [for (final value in saved['area'] as List<dynamic>) (value as num).toDouble()];
        area = Rect.fromLTWH(box[0], box[1], box[2], box[3]);
        patch = await decodeImageFromList(base64Decode(saved['png'] as String));
      }
      blocks.add(_Block(
        rect(item['text']),
        item['bubble'] == null ? null : rect(item['bubble']),
        item['translation'] as String,
        area,
        patch,
      ));
    }
    return _TranslatedPage(
      Size(((map['width'] ?? 0) as num).toDouble(), ((map['height'] ?? 0) as num).toDouble()),
      target,
      blocks,
    );
  }

  /// 排好的译文。颜色和字体不变时不重新排。
  List<_Placed> layout(Color color, String? font) {
    final key = '${color.toARGB32()}|$font';
    if (key != _layoutKey) {
      _layoutKey = key;
      _layout = [for (final block in blocks) ..._place(block, color, font)];
    }
    return _layout;
  }

  List<_Placed> _place(_Block block, Color color, String? font) {
    // 字号范围按 1000 像素宽的图定，大图按比例放大。
    final unit = max(1.0, size.width / 1000);
    final cjk = target == 'zh-CN' || target == 'zh-TW' || target == 'ja';
    var area = block.text;
    final bubble = block.bubble;
    if (cjk && bubble != null && area.height > area.width) {
      area = Rect.fromLTRB(
        bubble.left + bubble.width * 0.15,
        bubble.top + bubble.height * 0.15,
        bubble.right - bubble.width * 0.15,
        bubble.bottom - bubble.height * 0.15,
      );
    }
    final vertical = cjk && area.height > area.width;
    final text = target == 'en' || target == 'ko' ? block.translation : block.translation.replaceAll(' ', '');
    TextPainter painter(String text, double size) => TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(color: color, fontSize: size, height: 1.15, fontFamily: font),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout(maxWidth: vertical ? double.infinity : max(area.width, 1));

    bool fits(double size) {
      if (vertical) {
        return _columns(text, size, area.height).length * size * 1.15 <= area.width && size * 1.15 <= area.height;
      }
      final painted = painter(text, size);
      final ok = painted.height <= area.height && painted.minIntrinsicWidth <= area.width;
      painted.dispose();
      return ok;
    }

    // 找放得下的最大字号，都放不下时用最小的。
    var low = 10 * unit;
    var high = (area.shortestSide * 0.8).clamp(low, 64 * unit);
    if (fits(high)) {
      low = high;
    } else {
      while (high - low > unit / 2) {
        final middle = (low + high) / 2;
        if (fits(middle)) {
          low = middle;
        } else {
          high = middle;
        }
      }
    }
    if (!vertical) return [(text: painter(text, low), at: area.topLeft)];
    // 竖排从右往左，每个字在自己的格子里居中。
    final step = low * 1.15;
    final placed = <_Placed>[];
    var right = area.right;
    for (final column in _columns(text, low, area.height)) {
      var top = area.top;
      for (final char in column) {
        final glyph = painter(char, low);
        placed.add((text: glyph, at: Offset(right - step / 2 - glyph.width / 2, top)));
        top += step;
      }
      right -= step;
    }
    return placed;
  }

  static List<List<String>> _columns(String text, double size, double height) {
    final count = max(1, height ~/ (size * 1.15));
    final columns = <List<String>>[];
    for (final line in text.split('\n')) {
      final chars = line.characters.toList();
      for (var i = 0; i < chars.length; i += count) {
        columns.add(chars.sublist(i, min(i + count, chars.length)));
      }
    }
    return columns;
  }
}

class _TranslateTask {
  final String key;
  final String page;
  final ReadingSession? session;
  final Future<String> Function(String reading) load;
  final Completer<_TranslatedPage?> done = Completer();
  int users = 0;
  bool started = false;

  _TranslateTask(this.key, this.page, this.session, this.load);
}

/// 翻译排队。只开始当前页附近的，离开的页不会挡住后面的页。
class _TranslateQueue {
  static final instance = _TranslateQueue();

  /// 重新翻译很快（有 JSON 缓存），这里只留最近的，免得图块占太多内存。
  static const _keep = 40;

  final Map<String, _TranslateTask> _tasks = {};
  final Map<String, _TranslatedPage> _pages = {};
  int _running = 0;

  _TranslatedPage? find(String page) => _pages[page];

  _TranslateTask join(String page, ReadingSession? session, Future<String> Function(String reading) load) {
    final key = '${session?.id}|$page';
    final task = _tasks.putIfAbsent(key, () => _TranslateTask(key, page, session, load));
    task.users++;
    next();
    return task;
  }

  void leave(_TranslateTask task) {
    task.users--;
    if (task.users <= 0 && !task.started && identical(_tasks[task.key], task)) _tasks.remove(task.key);
  }

  void drop(ReadingSession session) => _tasks.removeWhere((_, task) => task.session == session);

  /// 设置变了。已经开始的会自己停下，它的结果不再使用。
  void clear() {
    _tasks.clear();
    _pages.clear();
  }

  void next() {
    // 在线接口有等待时间，可以先识别下一页。本地模型一次一页。
    final limit = imageTranslateMode == 'local' ? 1 : 2;
    while (_running < limit) {
      _TranslateTask? best;
      int? rank;
      for (final task in _tasks.values) {
        if (task.started) continue;
        final session = task.session;
        final value = session == null ? 0 : session._rank(task.page);
        if (value == null || (rank != null && value >= rank)) continue;
        best = task;
        rank = value;
      }
      if (best == null) return;
      best.started = true;
      _running++;
      unawaited(_run(best));
    }
  }

  Future<void> _run(_TranslateTask task) async {
    final target = imageTranslateTarget;
    _TranslatedPage? page;
    Object? error;
    try {
      await loadTranslateFont();
      page = await _TranslatedPage.parse(await task.load(task.session?.id ?? ''), target);
    } catch (err) {
      error = err;
    }
    _running--;
    if (identical(_tasks[task.key], task)) {
      _tasks.remove(task.key);
      if (page != null) {
        _pages[task.page] = page;
        if (_pages.length > _keep) _pages.remove(_pages.keys.first);
      }
    }
    if (error == null) {
      task.done.complete(page);
    } else {
      // 没有人等时不算未处理的异常。
      task.done.future.ignore();
      task.done.completeError(error);
    }
    next();
  }
}

/// 盖在一页图片上的译文、「翻译中」和错误提示。没有打开翻译时只显示图片。
class TranslateLayer extends StatefulWidget {
  /// 图片的编号，和建立 `ReadingSession` 时用的一致。
  final String page;
  final Future<String> Function(String reading) load;

  /// `child` 里图片的摆放方式，用来对齐。
  final BoxFit fit;
  final Widget child;

  const TranslateLayer({
    required this.page,
    required this.load,
    required this.child,
    this.fit = BoxFit.contain,
    super.key,
  });

  @override
  State<TranslateLayer> createState() => _TranslateLayerState();
}

class _TranslateLayerState extends State<TranslateLayer> {
  ReadingSession? _session;
  _TranslatedPage? _page;
  _TranslateTask? _task;
  Object? _error;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    translateEpoch.addListener(_restart);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ReadingScope.of(context);
    if (_started && session == _session) return;
    _started = true;
    _session = session;
    _request();
  }

  @override
  void didUpdateWidget(covariant TranslateLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) _request();
  }

  @override
  void dispose() {
    translateEpoch.removeListener(_restart);
    _leave();
    super.dispose();
  }

  void _leave() {
    final task = _task;
    _task = null;
    if (task != null) _TranslateQueue.instance.leave(task);
  }

  void _restart() {
    if (mounted) setState(_request);
  }

  void _request() {
    _leave();
    _page = null;
    _error = null;
    if (!imageTranslateActive) return;
    _page = _TranslateQueue.instance.find(widget.page);
    if (_page != null || (_session?.closed ?? false)) return;
    final task = _TranslateQueue.instance.join(widget.page, _session, widget.load);
    _task = task;
    task.done.future.then((page) {
      if (!mounted || !identical(_task, task)) return;
      _task = null;
      // 设置刚变过，按新设置再要一次。阅读已经结束时什么也不显示。
      setState(page == null ? _request : () => _page = page);
    }, onError: (Object err) {
      if (!mounted || !identical(_task, task)) return;
      _task = null;
      debugPrint('translate ${widget.page}: $err');
      setState(() => _error = err);
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final error = _error;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (page != null && page.blocks.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: translateStyle,
                builder: (context, _, __) => CustomPaint(
                  painter: _TranslatePainter(
                    page,
                    widget.fit,
                    imageTranslateErase,
                    translateTextColor,
                    translateFont(page.target),
                  ),
                ),
              ),
            ),
          ),
        if (error != null)
          _badge(
            onTap: () => setState(_request),
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  errorText(error),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.refresh, color: Colors.white, size: 16),
            ],
          )
        else if (_task != null)
          _badge(
            children: [
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              const SizedBox(width: 6),
              Text(onnxText('translating'), style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
      ],
    );
  }

  /// 右上角的提示。只有错误提示可以点，其余位置仍归阅读器。
  Widget _badge({VoidCallback? onTap, required List<Widget> children}) {
    final badge = DecoratedBox(
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
    return Positioned(
      right: 12,
      top: 12,
      child: onTap == null
          ? IgnorePointer(child: badge)
          : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: badge),
    );
  }
}

class _TranslatePainter extends CustomPainter {
  final _TranslatedPage page;
  final BoxFit fit;
  final String erase;
  final Color color;
  final String? font;

  _TranslatePainter(this.page, this.fit, this.erase, this.color, this.font);

  @override
  void paint(Canvas canvas, Size size) {
    if (page.size.isEmpty || size.isEmpty) return;
    // 图片可能放大过，这里只看比例，坐标始终按原图。
    final fitted = applyBoxFit(fit, page.size, size);
    final shown = Alignment.center.inscribe(fitted.destination, Offset.zero & size);
    final source = Alignment.center.inscribe(fitted.source, Offset.zero & page.size);
    if (source.isEmpty) return;
    canvas.save();
    canvas.clipRect(shown);
    canvas.translate(shown.left, shown.top);
    canvas.scale(shown.width / source.width, shown.height / source.height);
    canvas.translate(-source.left, -source.top);
    _cover(canvas);
    for (final item in page.layout(color, font)) {
      item.text.paint(canvas, item.at);
    }
    canvas.restore();
  }

  void _cover(Canvas canvas) {
    if (erase == 'lama') {
      final paint = Paint()..filterQuality = FilterQuality.medium;
      for (final block in page.blocks) {
        final patch = block.patch;
        if (patch == null) continue;
        canvas.drawImageRect(
          patch,
          Rect.fromLTWH(0, 0, patch.width.toDouble(), patch.height.toDouble()),
          block.patchArea!,
          paint,
        );
      }
      return;
    }
    final color = switch (erase) {
      'none' => null,
      'black' => const Color(0x80000000),
      'whiteSoft' => const Color(0x80FFFFFF),
      _ => translateHexColor(erase) ?? const Color(0xFFFFFFFF),
    };
    if (color == null) return;
    final paint = Paint()..color = color;
    for (final block in page.blocks) {
      canvas.drawRect(block.text, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TranslatePainter old) =>
      old.page != page || old.fit != fit || old.erase != erase || old.color != color || old.font != font;
}

/// 翻译设置变了，丢掉已有的译文，正在显示的页会重新请求。
void clearTranslatedPages() => _TranslateQueue.instance.clear();
