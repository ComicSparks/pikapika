import 'dart:async';

import 'package:flutter/material.dart';

import '../../basic/config/ImageUpscale.dart';
import '../../basic/config/OnnxModels.dart';
import 'Images.dart';
import 'translate_overlay.dart';

/// 和应用设置的接口。测试时替换。
class ReadingHooks {
  final void Function(String reading) end;
  final bool Function() translateOn;
  final String Function() translateTarget;
  final int Function() translateLimit;
  final int Function() processLimit;
  final String Function() processLabel;
  final Future<void> Function() loadFont;

  const ReadingHooks({
    required this.end,
    required this.translateOn,
    required this.translateTarget,
    required this.translateLimit,
    required this.processLimit,
    required this.processLabel,
    required this.loadFont,
  });
}

ReadingHooks readingHooks = ReadingHooks(
  end: endReading,
  translateOn: () => imageTranslateActive,
  translateTarget: () => imageTranslateTarget,
  // 在线接口有等待时间，可以先识别下一页。本地模型一次一页。
  translateLimit: () => imageTranslateMode == 'local' ? 1 : 2,
  processLimit: () => imageProcessLimit,
  processLabel: () => onnxText(imageUpscaleOn ? 'upscaling' : 'processing'),
  loadFont: loadTranslateFont,
);

/// 还不知道尺寸时，按常见漫画页的高宽比占位。
const readerPageRatio = 1.4;

/// 第一步的结果：处理过的图，或者原图。`pending` 表示还要再处理，`overlay` 是已经缓存的译文。
typedef PageFirst = ({String path, Size? size, bool pending, String overlay});

/// 一页怎么取。各应用只在这里不同。
class PageLoader {
  /// 图片的编号，只用来输出日志。
  final String name;

  /// 已经知道的原图尺寸。
  final Size? size;
  final Future<PageFirst> Function(String reading) first;
  final Future<String> Function(String reading) process;
  final Future<String> Function(String reading) translate;

  /// 删掉原图缓存，重新加载时用。
  final Future<void> Function() clear;
  final ImageProvider Function(String path) image;

  const PageLoader({
    required this.name,
    required this.first,
    required this.process,
    required this.translate,
    required this.clear,
    required this.image,
    this.size,
  });
}

/// 阅读已经结束，不是出错，不用提示。
bool isReadingEnded(Object error) => '$error'.contains('reading-ended');

enum _Work { load, process, translate }

class _Job {
  final PageState page;
  final _Work work;
  final String reading;

  /// 取图期间翻译设置变过，带回来的译文不能用。
  bool oldOverlay = false;
  bool cancelled = false;

  _Job(this.page, this.work, this.reading);
}

/// 一次阅读。打开一章建一个，关闭或切换章节时 `close`。
/// 每页的进度都记在这里，图片离开屏幕也不丢；只有当前页附近的才下载、处理和翻译。
class ReadingSession {
  static int _count = 0;
  static final Set<ReadingSession> _live = {};

  /// 同时下载的页数。滚远后还没下完的不占名额，但总数也有限。
  static const _downloads = 2;
  static const _downloadsWithOld = 4;

  /// 留在内存里的译文页数。更远的要用时再从磁盘缓存取。
  static const _overlays = 40;

  /// 阅读期间解码缓存的上限。屏幕上的图不受影响。
  static const _cacheBytes = 96 << 20;
  static int? _cacheBytesBefore;

  /// 每次都不同，旧章节晚一点关闭时不会影响新章节。
  final String id = '${DateTime.now().microsecondsSinceEpoch}-${_count++}';

  /// 当前页前后要下载和处理的页数。
  final int _before;
  final int _after;
  late final List<PageState> pages;

  /// 有页的原图尺寸变了。滚动阅读器要重新排版。
  final ValueNotifier<int> sizes = ValueNotifier(0);

  final Set<_Job> _jobs = {};
  int _current;
  int _attempt = 0;
  bool _closed = false;
  bool _queued = false;

  /// `spread` 是一屏的页数。
  ReadingSession(List<PageLoader> loaders, {int current = 0, int spread = 1})
      : _current = current,
        _before = spread,
        _after = spread > 1 ? 5 : 3 {
    pages = [for (var i = 0; i < loaders.length; i++) PageState._(this, i, loaders[i])];
    if (_live.isEmpty) {
      final cache = PaintingBinding.instance.imageCache;
      _cacheBytesBefore = cache.maximumSizeBytes;
      cache.maximumSizeBytes = _cacheBytes;
    }
    _live.add(this);
    _next();
  }

  bool get closed => _closed;

  /// 当前看到第几页。
  set current(int value) {
    if (value == _current) return;
    _current = value;
    _next();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _jobs.clear();
    for (final page in pages) {
      page._release();
    }
    _live.remove(this);
    if (_live.isEmpty) PaintingBinding.instance.imageCache.maximumSizeBytes = _cacheBytesBefore!;
    readingHooks.end(id);
  }

  /// 越小越先做。null 表示已经离开，不用做。
  int? _rank(PageState page, _Work work) {
    final translate = work == _Work.translate;
    final before = translate ? 1 : _before;
    final after = translate ? 3 : _after;
    final distance = page.index - _current;
    if (distance >= -before && distance <= after) return distance < 0 ? after - distance : distance;
    // 很矮的图一屏能放很多张，在屏幕附近的都要显示。
    return !translate && page._users > 0 ? before + after + distance.abs() : null;
  }

  /// 提前解码的范围，比下载少一页。
  bool _near(PageState page) {
    final distance = page.index - _current;
    return distance >= -_before && distance < _after;
  }

  /// 合并同一时刻的多次变化，也避免在布局过程中通知界面。
  void _next() {
    if (_queued || _closed) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!_closed) _schedule();
    });
  }

  void _schedule() {
    for (final job in _jobs) {
      if (job.cancelled || _rank(job.page, job.work) != null) continue;
      job.cancelled = true;
      readingHooks.end(job.reading);
    }
    _start(_Work.load);
    _start(_Work.process);
    _start(_Work.translate);
    for (final page in pages) {
      if (page._users > 0) continue;
      if (_rank(page, _Work.load) == null) {
        page._release();
      } else {
        page._prepare();
      }
    }
    _forget();
  }

  bool _full(_Work work) {
    final running = _jobs.where((job) => job.work == work);
    return switch (work) {
      _Work.load =>
        running.length >= _downloadsWithOld || running.where((job) => !job.cancelled).length >= _downloads,
      _Work.process => running.length >= readingHooks.processLimit(),
      _Work.translate => running.length >= readingHooks.translateLimit(),
    };
  }

  void _start(_Work work) {
    while (!_full(work)) {
      PageState? best;
      int? rank;
      for (final page in pages) {
        if (page._todo != work) continue;
        final value = _rank(page, work);
        if (value == null || (rank != null && value >= rank)) continue;
        best = page;
        rank = value;
      }
      if (best == null) return;
      unawaited(_run(best, work));
    }
  }

  Future<void> _run(PageState page, _Work work) async {
    // 每次请求一个编号，滚远时只结束这一页。
    final job = _Job(page, work, '$id/${_attempt++}');
    page._job = job;
    _jobs.add(job);
    final target = readingHooks.translateTarget();
    PageFirst? first;
    var text = '';
    Object? error;
    try {
      switch (work) {
        case _Work.load:
          first = await page.loader.first(job.reading);
        case _Work.process:
          text = await page.loader.process(job.reading);
        case _Work.translate:
          text = await page.loader.translate(job.reading);
      }
    } catch (err) {
      error = err;
    }
    _jobs.remove(job);
    if (_closed) return;
    if (identical(page._job, job)) {
      page._job = null;
      if (error != null) {
        // 放弃的页回来时重新做。
        if (!job.cancelled && !isReadingEnded(error)) page._fail(work, error);
      } else {
        switch (work) {
          case _Work.load:
            page._loaded(first!, job.oldOverlay ? '' : first.overlay, target);
          case _Work.process:
            page._processed(text);
          case _Work.translate:
            // 设置刚变过或已经离开，之后按新设置再要一次。
            if (!TranslatedPage.cancelled(text)) page._translated(text, target);
        }
      }
    }
    _next();
  }

  /// 丢下一页正在做的事，它的结果不再使用。
  void _abandon(PageState page) {
    final job = page._job;
    if (job == null) return;
    page._job = null;
    _jobs.remove(job);
    readingHooks.end(job.reading);
  }

  void _resize(PageState page, Size size) {
    if (size.isEmpty || page._size == size) return;
    page._size = size;
    scheduleMicrotask(() {
      if (!_closed) sizes.value++;
    });
  }

  void _forget() {
    final kept = [
      for (final page in pages)
        if (page._overlay != null) page,
    ];
    if (kept.length <= _overlays) return;
    kept.sort((a, b) => (a.index - _current).abs() - (b.index - _current).abs());
    for (final page in kept.skip(_overlays)) {
      if (page._users == 0 && page._job == null && _rank(page, _Work.load) == null) page._restart();
    }
  }
}

/// 图片处理设置变了，已经取到的图都要重新取。
void resetReadingImages() {
  for (final session in ReadingSession._live) {
    for (final page in session.pages) {
      session._abandon(page);
      page._restart();
      page._notify();
    }
    session._next();
  }
}

/// 翻译设置变了，丢掉已有的译文，附近的页重新请求。
void clearTranslatedPages() {
  for (final session in ReadingSession._live) {
    for (final page in session.pages) {
      final job = page._job;
      if (job?.work == _Work.translate) session._abandon(page);
      job?.oldOverlay = true;
      page._overlay = null;
      page._translateError = null;
      page._changed();
    }
    session._next();
  }
}

enum _Stage {
  /// 还没有图。
  waiting,

  /// 已经有原图，等待处理，或者处理失败。
  original,

  /// 最终要显示的图。
  done,
}

/// 拿着解码后的图，换图时新图已经准备好，不会闪。
class _HeldImage {
  final ImageStream _stream;
  final Completer<void> _done = Completer();
  late final ImageStreamListener _listener;
  Size? size;
  Object? error;
  bool released = false;

  _HeldImage(ImageProvider provider) : _stream = provider.resolve(ImageConfiguration.empty) {
    _listener = ImageStreamListener(
      (info, _) {
        size = Size(info.image.width.toDouble(), info.image.height.toDouble());
        info.dispose();
        if (!_done.isCompleted) _done.complete();
      },
      onError: (err, _) {
        error = err;
        if (!_done.isCompleted) _done.complete();
      },
    );
    _stream.addListener(_listener);
  }

  bool get ready => _done.isCompleted;

  Future<void> get done => _done.future;

  void release() {
    if (released) return;
    released = true;
    _stream.removeListener(_listener);
  }
}

/// 准备好的一页，图和译文一起换上。
class _Shown {
  final String path;
  final String? overlay;
  final TranslatedPage? translated;

  /// 没有在屏幕附近时为 null，只留在解码缓存里。
  final _HeldImage? image;

  const _Shown(this.path, this.overlay, this.translated, this.image);
}

class _Preparing {
  final String path;
  final String? overlay;

  const _Preparing(this.path, this.overlay);
}

/// 一页的进度：原图、处理、翻译依次进行。界面销毁后仍然保留，直到离开这一章。
class PageState extends ChangeNotifier {
  final ReadingSession _session;
  final int index;
  final PageLoader loader;

  Size? _size;
  _Stage _stage = _Stage.waiting;
  String? _path;
  String? _original;
  Object? _fetchError;
  Object? _processError;
  Object? _translateError;

  /// 译文的 JSON。null 表示还没有翻译。
  String? _overlay;
  String _target = '';

  _Job? _job;
  int _users = 0;
  _Shown? _shown;
  _Preparing? _preparing;
  bool _clearing = false;

  /// 文件可能刚被清理，坏了先重新取一次。
  bool _refetched = false;

  PageState._(this._session, this.index, this.loader) : _size = loader.size;

  /// 原图尺寸，处理后也按它排版。
  Size? get size => _size;

  /// 现在有的最好的图：处理后的，或者原图。
  String? get path => _path;

  _Work? get _todo {
    if (_job != null || _clearing) return null;
    switch (_stage) {
      case _Stage.waiting:
        return _fetchError == null ? _Work.load : null;
      case _Stage.original:
        return _processError == null ? _Work.process : null;
      case _Stage.done:
        // 图先显示出来，再开始翻译。
        final shown = _shown;
        final visible = _users == 0 || (shown?.image != null && shown?.path == _path);
        return visible && _overlay == null && _translateError == null && readingHooks.translateOn()
            ? _Work.translate
            : null;
    }
  }

  void _loaded(PageFirst first, String overlay, String target) {
    _path = first.path;
    _original = first.pending ? first.path : null;
    _stage = first.pending ? _Stage.original : _Stage.done;
    if (overlay.isNotEmpty) {
      _overlay = overlay;
      _target = target;
      _translateError = null;
    }
    final size = first.size;
    if (size != null) _session._resize(this, size);
    _changed();
  }

  void _processed(String path) {
    _path = path;
    _stage = _Stage.done;
    _changed();
  }

  void _translated(String overlay, String target) {
    _overlay = overlay;
    _target = target;
    _changed();
  }

  void _fail(_Work work, Object error) {
    debugPrint('${work.name} ${loader.name}: $error');
    switch (work) {
      case _Work.load:
        _fetchError = error;
      case _Work.process:
        _processError = error;
      case _Work.translate:
        _translateError = error;
    }
    _changed();
  }

  /// 图要重新取。正在显示的先留着，取到后再换。
  void _restart() {
    _stage = _Stage.waiting;
    _path = null;
    _original = null;
    _fetchError = null;
    _processError = null;
    _preparing = null;
    if (_users == 0) {
      _release();
      _overlay = null;
    }
  }

  void _notify() => notifyListeners();

  void _changed() {
    _prepare();
    notifyListeners();
  }

  /// 解码图片、解析译文，都好了再一起换上。没有显示的页只准备最终要显示的图。
  void _prepare() {
    final path = _path;
    if (path == null || _session._closed) return;
    final settled = _stage == _Stage.done || _processError != null;
    if (_users == 0 && !(settled && _session._near(this))) return;
    final overlay = _stage == _Stage.done && readingHooks.translateOn() ? _overlay : null;
    final old = _shown;
    if (old != null && old.path == path && old.overlay == overlay && (old.image != null || _users == 0)) {
      _preparing = null;
      return;
    }
    final running = _preparing;
    if (running != null && running.path == path && running.overlay == overlay) return;
    final task = _preparing = _Preparing(path, overlay);
    final held = old?.path == path ? old?.image : null;
    final image = held ?? _HeldImage(loader.image(path));
    final translated = old?.overlay == overlay ? old?.translated : null;
    if (image.ready && (overlay == null || translated != null)) {
      _show(task, image, translated);
      return;
    }
    unawaited(_finish(task, image, translated));
  }

  Future<void> _finish(_Preparing task, _HeldImage image, TranslatedPage? old) async {
    var translated = old;
    Object? error;
    if (task.overlay != null && translated == null) {
      try {
        await readingHooks.loadFont();
        translated = await TranslatedPage.parse(task.overlay!, _target);
      } catch (err) {
        error = err;
      }
    }
    await image.done;
    if (!identical(_preparing, task)) {
      // 等待期间又变了，或者已经滚远。
      if (!identical(image, _shown?.image)) image.release();
      if (!identical(translated, _shown?.translated)) translated?.dispose();
      if (_users == 0 && _shown == null) unawaited(loader.image(task.path).evict());
      return;
    }
    if (image.released) {
      // 等待期间离开过又回来，重新拿一次。
      _preparing = null;
      if (!identical(translated, _shown?.translated)) translated?.dispose();
      _changed();
      return;
    }
    if (error != null) {
      _overlay = null;
      _translateError = error;
    }
    _show(task, image, translated);
    notifyListeners();
    _session._next();
  }

  void _show(_Preparing task, _HeldImage image, TranslatedPage? translated) {
    _preparing = null;
    final error = image.error;
    if (error != null) {
      image.release();
      translated?.dispose();
      unawaited(loader.image(task.path).evict());
      _broken(task.path, error);
      return;
    }
    _refetched = false;
    if (_size == null) _session._resize(this, image.size!);
    final old = _shown;
    final keep = _users > 0;
    _shown = _Shown(task.path, translated == null ? null : task.overlay, translated, keep ? image : null);
    if (old != null) {
      if (!identical(old.image, image)) old.image?.release();
      if (!identical(old.translated, translated)) old.translated?.dispose();
      if (old.path != task.path) unawaited(loader.image(old.path).evict());
    }
    if (!keep) image.release();
  }

  void _broken(String path, Object error) {
    debugPrint('decode ${loader.name}: $error');
    _release();
    final original = _original;
    if (original != null && original != path) {
      _path = original;
      _stage = _Stage.original;
      _processError = error;
      scheduleMicrotask(_changed);
      return;
    }
    _path = null;
    _stage = _Stage.waiting;
    if (_refetched) {
      _fetchError = error;
    } else {
      _refetched = true;
    }
  }

  /// 放开解码后的图和去字的小块。进度保留。
  void _release() {
    _preparing = null;
    final shown = _shown;
    if (shown == null) return;
    _shown = null;
    shown.image?.release();
    shown.translated?.dispose();
    unawaited(loader.image(shown.path).evict());
  }

  void _enter() {
    _users++;
    // 已经解码过的马上可以显示。
    _prepare();
    _session._next();
  }

  void _leave() {
    _users--;
    final shown = _shown;
    if (_users == 0 && shown?.image != null) {
      shown!.image!.release();
      _shown = _Shown(shown.path, shown.overlay, shown.translated, null);
    }
    _session._next();
  }

  /// 再取一次原图。
  void retry() {
    _fetchError = null;
    notifyListeners();
    _session._next();
  }

  /// 删掉缓存的原图，重新下载。
  Future<void> reload() async {
    _session._abandon(this);
    _release();
    _restart();
    _clearing = true;
    notifyListeners();
    try {
      await loader.clear();
    } catch (err) {
      debugPrint('clear ${loader.name}: $err');
    }
    _clearing = false;
    _session._next();
  }

  void _retryProcess() {
    _processError = null;
    notifyListeners();
    _session._next();
  }

  void _retryTranslate() {
    _translateError = null;
    notifyListeners();
    _session._next();
  }
}

/// 阅读器里的一页。图片怎么摆、加载和出错时显示什么由各应用决定。
class ReaderPageView extends StatefulWidget {
  final PageState page;

  /// `image` 里图片的摆放方式，译文按它对齐。
  final BoxFit fit;
  final WidgetBuilder loading;
  final Widget Function(BuildContext context, Object error) error;
  final Widget Function(BuildContext context, String path) image;

  const ReaderPageView({
    required this.page,
    required this.fit,
    required this.loading,
    required this.error,
    required this.image,
    super.key,
  });

  @override
  State<ReaderPageView> createState() => _ReaderPageViewState();
}

class _ReaderPageViewState extends State<ReaderPageView> {
  @override
  void initState() {
    super.initState();
    _bind(widget.page);
  }

  @override
  void didUpdateWidget(covariant ReaderPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.page, widget.page)) return;
    _unbind(oldWidget.page);
    _bind(widget.page);
  }

  @override
  void dispose() {
    _unbind(widget.page);
    super.dispose();
  }

  void _bind(PageState page) {
    page.addListener(_changed);
    page._enter();
  }

  void _unbind(PageState page) {
    page.removeListener(_changed);
    page._leave();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final error = page._fetchError;
    if (error != null) return widget.error(context, error);
    final shown = page._shown;
    if (shown?.image == null) return widget.loading(context);
    final translated = shown!.translated;
    final badge = _badge(page);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.image(context, shown.path),
        if (translated != null) Positioned.fill(child: TranslateOverlay(translated, widget.fit)),
        if (badge != null) Positioned(right: 12, top: 12, child: badge),
      ],
    );
  }

  /// 右上角的提示，同时只有一个。先是处理，处理完才是翻译。
  Widget? _badge(PageState page) {
    switch (page._stage) {
      case _Stage.waiting:
        return null;
      case _Stage.original:
        final error = page._processError;
        return error == null
            ? _Badge.running(readingHooks.processLabel())
            : _Badge.failed(errorText(error), page._retryProcess);
      case _Stage.done:
        // 处理后的图还在解码，屏幕上仍是原图。
        if (page._original != null && page._shown?.path == page._original && page._path != page._original) {
          return _Badge.running(readingHooks.processLabel());
        }
        if (!readingHooks.translateOn()) return null;
        final error = page._translateError;
        if (error != null) return _Badge.failed(errorText(error), page._retryTranslate);
        return page._overlay == null ? _Badge.running(onnxText('translating')) : null;
    }
  }
}

class _Badge extends StatelessWidget {
  final String text;

  /// 只有错误提示可以点，其余位置仍归阅读器。
  final VoidCallback? onRetry;

  const _Badge.running(this.text) : onRetry = null;

  const _Badge.failed(this.text, VoidCallback this.onRetry);

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Colors.white, fontSize: 12);
    final badge = DecoratedBox(
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: onRetry == null
              ? [
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  const SizedBox(width: 6),
                  Text(text, style: style),
                ]
              : [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: style),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.refresh, color: Colors.white, size: 16),
                ],
        ),
      ),
    );
    return onRetry == null
        ? IgnorePointer(child: badge)
        : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onRetry, child: badge);
  }
}
