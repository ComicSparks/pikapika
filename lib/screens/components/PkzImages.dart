import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Method.dart';
import 'dart:ui' as ui;
import 'Images.dart';

// 从本地加载图片
class PkzImageProvider extends ImageProvider<PkzImageProvider> {
  final String pkzPath;
  final String path;
  final double scale;
  final bool process;

  PkzImageProvider(this.pkzPath, this.path, {this.scale = 1.0, this.process = false});

  @override
  ImageStreamCompleter loadImage(
    PkzImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key),
      scale: key.scale,
    );
  }

  @override
  Future<PkzImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<PkzImageProvider>(this);
  }

  Future<ui.Codec> _loadAsync(PkzImageProvider key) async {
    assert(key == this);
    return ui.instantiateImageCodec(await method.loadPkzFile(pkzPath, path, process: process, reading: ''));
  }

  @override
  bool operator ==(dynamic other) {
    if (other.runtimeType != runtimeType) return false;
    final PkzImageProvider typedOther = other;
    return pkzPath == typedOther.pkzPath &&
        path == typedOther.path &&
        scale == typedOther.scale &&
        process == typedOther.process;
  }

  @override
  int get hashCode => Object.hash(pkzPath, path, scale, process);

  @override
  String toString() => '$runtimeType('
      ' pkzPath: ${describeIdentity(pkzPath)},'
      ' path: ${describeIdentity(path)},'
      ' scale: $scale'
      ')';
}

// 远端图片
class PkzImage extends StatefulWidget {
  final String pkzPath;
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  const PkzImage({
    Key? key,
    required this.pkzPath,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _PkzImageState();
}

class _PkzImageState extends State<PkzImage> {
  late bool _mock;

  @override
  void initState() {
    _mock = widget.path == "";
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    if (_mock) {
      return buildMock(widget.width, widget.height);
    }
    return RetryImage(
      image: PkzImageProvider(widget.pkzPath, widget.path),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
    );
  }
}

// 远端图片
class PkzLoadingImage extends StatefulWidget {
  final String pkzPath;
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Function(Size)? onTrueSize;
  final bool process;

  const PkzLoadingImage({
    Key? key,
    required this.pkzPath,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.onTrueSize,
    this.process = false,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _PkzLoadingImageState();
}

class _PkzLoadingImageState extends State<PkzLoadingImage> {
  late bool _mock;

  @override
  void initState() {
    _mock = widget.path == "";
    if (!_mock) _noteSize();
    super.initState();
  }

  /// 报告图片尺寸。取图失败时由下面的图片显示错误。
  Future<void> _noteSize() async {
    if (widget.onTrueSize == null) return;
    try {
      final image = await decodeImageFromList(await method.loadPkzFile(widget.pkzPath, widget.path, process: widget.process, reading: ''));
      if (mounted) {
        widget.onTrueSize!(Size(image.width.toDouble(), image.height.toDouble()));
      }
    } catch (err) {
      print("$err");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_mock) {
      return buildMock(widget.width, widget.height);
    }
    return RetryImage(
      image: PkzImageProvider(widget.pkzPath, widget.path, process: widget.process),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      onRetry: _noteSize,
    );
  }
}
