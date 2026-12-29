import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../basic/Method.dart';
import 'Images.dart';
import 'translate_overlay.dart';

/// 阅读页的编号，和 Rust 里的来源编号一致，建立 `ReadingSession` 时也用它。
String readerPageKey({
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
}) {
  if (pkzPath != null && pkzInner != null) return '$pkzPath\n$pkzInner';
  if (downloadPath != null && downloadPath.isNotEmpty) return downloadPath;
  return '$fileServer\n$path';
}

typedef ReaderSource = ({String path, Size size});

final Map<String, Future<ReaderSource>> _fetches = {};
final Map<String, ReaderSource> _sources = {};

/// 图片处理设置变了，丢掉已经取到的路径和解码结果。
void resetReaderPages() {
  _fetches.clear();
  _sources.clear();
  PaintingBinding.instance.imageCache.clear();
}

Future<Size> _sizeOf(String file) async {
  final bytes = await File(file).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final size = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
  frame.image.dispose();
  codec.dispose();
  return size;
}

Future<String> _pkzFile(String pkzPath, String inner, String reading) async {
  final bytes = await method.loadPkzFile(pkzPath, inner, process: true, reading: reading);
  final dir = Directory('${Directory.systemTemp.path}/pikapika-reader');
  await dir.create(recursive: true);
  final name = readerPageKey(pkzPath: pkzPath, pkzInner: inner, fileServer: '', path: '').hashCode.abs();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<ReaderSource> fetchReaderPage({
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
  required String reading,
}) {
  final key = readerPageKey(
    pkzPath: pkzPath,
    pkzInner: pkzInner,
    downloadPath: downloadPath,
    fileServer: fileServer,
    path: path,
  );
  final running = _fetches[key];
  if (running != null) return running;
  late final Future<ReaderSource> fetch;
  fetch = () async {
    await null;
    try {
      final String file;
      if (pkzPath != null && pkzInner != null) {
        file = await _pkzFile(pkzPath, pkzInner, reading);
      } else if (downloadPath != null && downloadPath.isNotEmpty) {
        file = await method.downloadImagePath(downloadPath, process: true, reading: reading);
      } else {
        file = (await method.remoteImageData(fileServer, path, process: true, reading: reading)).finalPath;
      }
      final source = (path: file, size: await _sizeOf(file));
      if (identical(_fetches[key], fetch)) _sources[key] = source;
      return source;
    } finally {
      if (identical(_fetches[key], fetch)) _fetches.remove(key);
    }
  }();
  _fetches[key] = fetch;
  return fetch;
}

Future<String> translateReaderPage({
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
  required String reading,
}) {
  if (pkzPath != null && pkzInner != null) {
    return method.translatePkzFile(pkzPath, pkzInner, reading: reading);
  }
  if (downloadPath != null && downloadPath.isNotEmpty) {
    return method.translateDownloadImage(downloadPath, reading: reading);
  }
  return method.translateRemoteImage(fileServer, path, reading: reading);
}

/// 提前取一页。失败时等翻到那一页再提示。
Future<void> preloadReaderPage(
  BuildContext context, {
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
  required ReadingSession session,
}) async {
  final key = readerPageKey(
    pkzPath: pkzPath,
    pkzInner: pkzInner,
    downloadPath: downloadPath,
    fileServer: fileServer,
    path: path,
  );
  try {
    final source = _sources[key] ??
        await fetchForReading(
          session,
          () => fetchReaderPage(
            pkzPath: pkzPath,
            pkzInner: pkzInner,
            downloadPath: downloadPath,
            fileServer: fileServer,
            path: path,
            reading: session.id,
          ),
        );
    if (context.mounted) {
      await precacheImage(ResourceFileImageProvider(source!.path), context);
    }
  } catch (err) {
    if (!isReadingEnded(err)) debugPrint('preload $key: $err');
  }
}

class ReaderPageLoader extends ChangeNotifier {
  final String? pkzPath;
  final String? pkzInner;
  final String? downloadPath;
  final String fileServer;
  final String path;
  final ReadingSession? session;

  ReaderSource? _source;
  Object? _error;
  bool _closed = false;

  ReaderPageLoader({
    this.pkzPath,
    this.pkzInner,
    this.downloadPath,
    required this.fileServer,
    required this.path,
    required this.session,
  }) {
    _source = _sources[key];
    if (_source == null) _start();
  }

  String get key => readerPageKey(
        pkzPath: pkzPath,
        pkzInner: pkzInner,
        downloadPath: downloadPath,
        fileServer: fileServer,
        path: path,
      );

  String? get file => _source?.path;
  Object? get error => _error;
  Size? get size => _source?.size;

  void retry() {
    _error = null;
    _start();
    notifyListeners();
  }

  Future<void> _start() async {
    try {
      _source = await fetchForReading(
        session,
        () => fetchReaderPage(
          pkzPath: pkzPath,
          pkzInner: pkzInner,
          downloadPath: downloadPath,
          fileServer: fileServer,
          path: path,
          reading: session?.id ?? '',
        ),
      );
    } catch (err) {
      if (isReadingEnded(err)) return;
      _error = err;
    }
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

Widget translatedReaderPage({
  required String page,
  required BoxFit fit,
  required Widget child,
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
}) {
  return TranslateLayer(
    page: page,
    fit: fit,
    load: (reading) => translateReaderPage(
      pkzPath: pkzPath,
      pkzInner: pkzInner,
      downloadPath: downloadPath,
      fileServer: fileServer,
      path: path,
      reading: reading,
    ),
    child: child,
  );
}

/// 滚动阅读器里的一页。
class ReaderWebToonPage extends StatefulWidget {
  final String? pkzPath;
  final String? pkzInner;
  final String? downloadPath;
  final String fileServer;
  final String path;
  final Size size;
  final void Function(Size size)? onTrueSize;

  const ReaderWebToonPage({
    super.key,
    this.pkzPath,
    this.pkzInner,
    this.downloadPath,
    required this.fileServer,
    required this.path,
    required this.size,
    this.onTrueSize,
  });

  @override
  State<ReaderWebToonPage> createState() => _ReaderWebToonPageState();
}

class _ReaderWebToonPageState extends State<ReaderWebToonPage> with AutomaticKeepAliveClientMixin {
  ReaderPageLoader? _loader;
  ReadingSession? _session;
  Size? _reported;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ReadingScope.of(context);
    if (_loader != null && session == _session) return;
    _session = session;
    _bind();
  }

  @override
  void didUpdateWidget(covariant ReaderWebToonPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileServer != widget.fileServer ||
        oldWidget.path != widget.path ||
        oldWidget.downloadPath != widget.downloadPath ||
        oldWidget.pkzPath != widget.pkzPath ||
        oldWidget.pkzInner != widget.pkzInner) {
      _bind();
    }
  }

  @override
  void dispose() {
    _loader?.dispose();
    super.dispose();
  }

  void _bind() {
    _reported = null;
    _loader?.dispose();
    _loader = ReaderPageLoader(
      pkzPath: widget.pkzPath,
      pkzInner: widget.pkzInner,
      downloadPath: widget.downloadPath,
      fileServer: widget.fileServer,
      path: widget.path,
      session: _session,
    )..addListener(_changed);
    if (_loader!.size != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _report();
      });
    }
  }

  void _changed() {
    if (!mounted) return;
    _report();
    setState(() {});
  }

  void _report() {
    final size = _loader?.size;
    if (size == null || size == _reported) return;
    _reported = size;
    widget.onTrueSize?.call(size);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final loader = _loader;
    if (loader == null) return buildLoading(widget.size.width, widget.size.height);
    final file = loader.file;
    if (file == null) {
      if (loader.error == null) return buildLoading(widget.size.width, widget.size.height);
      return buildError(widget.size.width, widget.size.height, error: loader.error, onRetry: loader.retry);
    }
    return translatedReaderPage(
      page: loader.key,
      fit: BoxFit.cover,
      pkzPath: widget.pkzPath,
      pkzInner: widget.pkzInner,
      downloadPath: widget.downloadPath,
      fileServer: widget.fileServer,
      path: widget.path,
      child: buildFile(file, widget.size.width, widget.size.height, context: context),
    );
  }
}

/// 翻页阅读器里的一页。
class ReaderPageImage extends StatefulWidget {
  final String? pkzPath;
  final String? pkzInner;
  final String? downloadPath;
  final String fileServer;
  final String path;

  const ReaderPageImage({
    super.key,
    this.pkzPath,
    this.pkzInner,
    this.downloadPath,
    required this.fileServer,
    required this.path,
  });

  @override
  State<ReaderPageImage> createState() => _ReaderPageImageState();
}

class _ReaderPageImageState extends State<ReaderPageImage> {
  ReaderPageLoader? _loader;
  ReadingSession? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ReadingScope.of(context);
    if (_loader != null && session == _session) return;
    _session = session;
    _bind();
  }

  @override
  void didUpdateWidget(covariant ReaderPageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileServer != widget.fileServer ||
        oldWidget.path != widget.path ||
        oldWidget.downloadPath != widget.downloadPath ||
        oldWidget.pkzPath != widget.pkzPath ||
        oldWidget.pkzInner != widget.pkzInner) {
      _bind();
    }
  }

  @override
  void dispose() {
    _loader?.dispose();
    super.dispose();
  }

  void _bind() {
    _loader?.dispose();
    _loader = ReaderPageLoader(
      pkzPath: widget.pkzPath,
      pkzInner: widget.pkzInner,
      downloadPath: widget.downloadPath,
      fileServer: widget.fileServer,
      path: widget.path,
      session: _session,
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  Widget build(BuildContext context) {
    final loader = _loader;
    if (loader == null) {
      return LayoutBuilder(builder: (context, constraints) => buildLoading(constraints.maxWidth, constraints.maxHeight));
    }
    final file = loader.file;
    if (file == null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          if (loader.error == null) return buildLoading(constraints.maxWidth, constraints.maxHeight);
          return buildError(constraints.maxWidth, constraints.maxHeight, error: loader.error, onRetry: loader.retry);
        },
      );
    }
    return translatedReaderPage(
      page: loader.key,
      fit: BoxFit.contain,
      pkzPath: widget.pkzPath,
      pkzInner: widget.pkzInner,
      downloadPath: widget.downloadPath,
      fileServer: widget.fileServer,
      path: widget.path,
      child: Image(
        image: ResourceFileImageProvider(file),
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.high,
        errorBuilder: (context, error, stack) => LayoutBuilder(
          builder: (context, constraints) =>
              buildError(constraints.maxWidth, constraints.maxHeight, error: error, onRetry: loader.retry),
        ),
      ),
    );
  }
}
