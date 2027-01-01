import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pikapika/src/rust/pica/dto.dart' show ReaderPageRef;

import '../../basic/Method.dart';
import '../../basic/config/ImageUpscale.dart';
import '../../basic/config/OnnxModels.dart';
import 'Images.dart';
import 'reading_session.dart';

/// 一页怎么取，建立 `ReadingSession` 时使用。来源是 PKZ、已下载、在线三种之一。
PageLoader readerPageLoader({
  String? pkzPath,
  String? pkzInner,
  String? downloadPath,
  required String fileServer,
  required String path,
  int? width,
  int? height,
}) {
  final page = ReaderPageRef(
    pkzPath: pkzPath ?? '',
    pkzInner: pkzInner ?? '',
    downloadPath: downloadPath ?? '',
    fileServer: fileServer,
    path: path,
    tempDir: '${Directory.systemTemp.path}/pikapika-reader',
  );
  return PageLoader(
    name: pkzInner ?? downloadPath ?? path,
    size: _size(width, height),
    first: (reading) async {
      final first = await method.readerPageSource(page, reading: reading);
      return (
        path: first.path,
        size: _size(first.width, first.height),
        pending: first.pending,
        overlay: first.overlay,
      );
    },
    process: (reading) async {
      if (imageOnnxProcessOn) await guardColorizeQuota();
      return method.readerPageProcess(page, reading: reading);
    },
    translate: (reading) {
      if (pkzPath != null && pkzInner != null) return method.translatePkzFile(pkzPath, pkzInner, reading: reading);
      if (page.downloadPath.isNotEmpty) return method.translateDownloadImage(page.downloadPath, reading: reading);
      return method.translateRemoteImage(fileServer, path, reading: reading);
    },
    // 出错的原图不会写进缓存，重试时会重新下载。
    clear: () async {},
    image: (path) => ResourceFileImageProvider(path),
  );
}

Size? _size(int? width, int? height) =>
    (width ?? 0) > 0 && (height ?? 0) > 0 ? Size(width!.toDouble(), height!.toDouble()) : null;

/// 图片处理设置变了，丢掉已经取到的路径和解码结果。
void resetReaderPages() {
  resetReadingImages();
  PaintingBinding.instance.imageCache.clear();
}

/// 滚动阅读器里的一页，大小由阅读器给出。
class ReaderWebToonPage extends StatelessWidget {
  final PageState page;
  final Size size;

  const ReaderWebToonPage(this.page, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => ReaderPageView(
        page: page,
        fit: BoxFit.cover,
        loading: (context) => buildLoading(size.width, size.height),
        error: (context, error) => buildError(size.width, size.height, error: error, onRetry: page.retry),
        image: (context, path) => buildFile(path, size.width, size.height, context: context, gapless: true),
      );
}

/// 翻页阅读器里的一页，大小由外层决定。
class ReaderPageImage extends StatelessWidget {
  final PageState page;

  const ReaderPageImage(this.page, {super.key});

  Widget _failed(Object error) => LayoutBuilder(
        builder: (context, constraints) =>
            buildError(constraints.maxWidth, constraints.maxHeight, error: error, onRetry: page.retry),
      );

  @override
  Widget build(BuildContext context) => ReaderPageView(
        page: page,
        fit: BoxFit.contain,
        loading: (context) => LayoutBuilder(
          builder: (context, constraints) => buildLoading(constraints.maxWidth, constraints.maxHeight),
        ),
        error: (context, error) => _failed(error),
        image: (context, path) => Image(
          image: ResourceFileImageProvider(path),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.high,
          errorBuilder: (context, error, stack) => _failed(error),
        ),
      );
}
