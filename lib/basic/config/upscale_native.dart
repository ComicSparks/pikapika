part of 'ImageUpscale.dart';

const _rustLibStem = 'rust_lib_pikapika';
const _wroteCache = 0;

final Map<String, Future<String>> _upscaleJobs = {};

/// Rust 读原图并写出缓存。这里只加载要显示的文件。
ImageStreamCompleter upscaleImageStream({
  required String sourceId,
  required Future<({String path, String? root})> Function() locate,
}) {
  return _UpscaleStream(sourceId: sourceId, locate: locate);
}

ImageStreamCompleter upscalePkzStream({
  required String sourceId,
  required String pkzPath,
  required String innerPath,
  required Future<String?> Function() root,
}) {
  return _UpscaleStream(
    sourceId: sourceId,
    locate: () async => (path: '', root: await root()),
    pkzPath: pkzPath,
    innerPath: innerPath,
  );
}

class _UpscaleStream extends ImageStreamCompleter {
  _UpscaleStream({
    required String sourceId,
    required Future<({String path, String? root})> Function() locate,
    String? pkzPath,
    String? innerPath,
  }) {
    _run(sourceId, locate, pkzPath, innerPath);
  }

  Future<void> _run(
    String sourceId,
    Future<({String path, String? root})> Function() locate,
    String? pkzPath,
    String? innerPath,
  ) async {
    try {
      final located = await locate();
      final isPkz = pkzPath != null && innerPath != null;
      final plain = isPkz ? _plainFile(located.root, sourceId) : null;
      final show = isPkz ? plain?.path : located.path;
      if (show == null || show.isEmpty) {
        throw StateError('missing image file');
      }
      final cache = _cacheFile(located.root, sourceId);
      if (_mode == ImageUpscaleMode.off || cache == null) {
        final path = isPkz ? await _once(show, () => _limit(() => _extractPkz(pkzPath, innerPath, show))) : show;
        setImage(ImageInfo(image: await _frameFile(path), scale: 1));
        return;
      }
      if (await _ready(cache.path)) {
        try {
          setImage(ImageInfo(image: await _frameFile(cache.path), scale: 1));
          return;
        } catch (_) {
          try {
            await cache.delete();
          } catch (_) {}
        }
      }
      final shown = await _once(cache.path, () {
        return _limit(() => _make(
              source: located.path,
              dest: cache.path,
              show: show,
              pkzPath: pkzPath,
              innerPath: innerPath,
            ));
      });
      setImage(ImageInfo(image: await _frameFile(shown), scale: 1));
    } catch (err, stack) {
      reportError(exception: err, stack: stack);
    }
  }
}

Future<String> _once(String key, Future<String> Function() job) {
  return _upscaleJobs.putIfAbsent(key, () {
    final future = job();
    future.whenComplete(() => _upscaleJobs.remove(key));
    return future;
  });
}

Future<String> _extractPkz(String pkzPath, String innerPath, String plain) async {
  if (await _ready(plain)) return plain;
  await _native(pkz: true, source: '', destination: plain, fallback: plain, pkzPath: pkzPath, innerPath: innerPath);
  if (!await _ready(plain)) throw StateError('pkz image is empty');
  return plain;
}

Future<String> _make({
  required String source,
  required String dest,
  required String show,
  String? pkzPath,
  String? innerPath,
}) async {
  if (await _ready(dest)) return dest;
  final pkz = pkzPath != null && innerPath != null;
  final code = await _native(
    pkz: pkz,
    source: source,
    destination: dest,
    fallback: show,
    pkzPath: pkzPath ?? '',
    innerPath: innerPath ?? '',
  );
  if (code == _wroteCache && await _ready(dest)) return dest;
  return show;
}

File? _cacheFile(String? root, String sourceId) {
  if (root == null || root.isEmpty) return null;
  final scale = _factor == 0 ? 'w$_viewWidth' : '$_factor';
  final name = md5.convert(utf8.encode('$sourceId|${_type.name}|$_param|$scale'));
  return File('${_join(root, 'upscale')}${Platform.pathSeparator}$name.png');
}

File? _plainFile(String? root, String sourceId) {
  if (root == null || root.isEmpty) return null;
  final name = md5.convert(utf8.encode(sourceId));
  return File('${_join(root, 'upscale')}${Platform.pathSeparator}plain${Platform.pathSeparator}$name');
}

String _join(String root, String name) {
  if (root.endsWith('/') || root.endsWith('\\')) return '$root$name';
  return '$root${Platform.pathSeparator}$name';
}

Future<bool> _ready(String path) async {
  final file = File(path);
  return await file.exists() && await file.length() > 0;
}

Future<ui.Image> _frameFile(String path) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  final codec = await ui.instantiateImageCodecFromBuffer(buffer);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

Future<int> _native({
  required bool pkz,
  required String source,
  required String destination,
  required String fallback,
  required String pkzPath,
  required String innerPath,
}) {
  final args = _ScaleArgs.capture(
    pkz: pkz,
    source: source,
    destination: destination,
    fallback: fallback,
    pkzPath: pkzPath,
    innerPath: innerPath,
  );
  return Isolate.run(() => _scaleBlocking(args));
}

class _ScaleArgs {
  final bool pkz;
  final String source;
  final String destination;
  final String fallback;
  final String pkzPath;
  final String innerPath;
  final String method;
  final String param;
  final int factor;
  final String mode;
  final int threshold;
  final int narrow;
  final int wide;
  final int screenWidth;
  final String device;
  final int gpuVendor;
  final int gpuDevice;
  final String gpuName;
  final String gpuBackend;

  _ScaleArgs({
    required this.pkz,
    required this.source,
    required this.destination,
    required this.fallback,
    required this.pkzPath,
    required this.innerPath,
    required this.method,
    required this.param,
    required this.factor,
    required this.mode,
    required this.threshold,
    required this.narrow,
    required this.wide,
    required this.screenWidth,
    required this.device,
    required this.gpuVendor,
    required this.gpuDevice,
    required this.gpuName,
    required this.gpuBackend,
  });

  static _ScaleArgs capture({
    required bool pkz,
    required String source,
    required String destination,
    required String fallback,
    required String pkzPath,
    required String innerPath,
  }) {
    return _ScaleArgs(
      pkz: pkz,
      source: source,
      destination: destination,
      fallback: fallback,
      pkzPath: pkzPath,
      innerPath: innerPath,
      method: _type.name,
      param: _param,
      factor: _factor,
      mode: _mode.name,
      threshold: _threshold,
      narrow: _narrow,
      wide: _wide,
      screenWidth: _viewWidth,
      device: _device == 'gpu' ? 'gpu' : 'cpu',
      gpuVendor: _gpuVendor,
      gpuDevice: _gpuDeviceId,
      gpuName: _gpuName,
      gpuBackend: _gpuBackend,
    );
  }
}

DynamicLibrary _openUpscaleLib() {
  if (Platform.isAndroid) return DynamicLibrary.open('lib$_rustLibStem.so');
  if (Platform.isWindows) return DynamicLibrary.open('$_rustLibStem.dll');
  if (Platform.isLinux) return DynamicLibrary.open('lib$_rustLibStem.so');
  return DynamicLibrary.process();
}

int _scaleBlocking(_ScaleArgs args) {
  final lib = _openUpscaleLib();
  final err = calloc<Uint8>(512);
  final owned = <Pointer<NativeType>>[err];
  Pointer<Utf8> text(String value) {
    final ptr = value.toNativeUtf8();
    owned.add(ptr);
    return ptr;
  }

  try {
    final int code;
    
    if (args.pkz) {
      final scale = lib.lookupFunction<
          Int32 Function(
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Uint32,
            Pointer<Utf8>,
            Uint32,
            Uint32,
            Uint32,
            Uint32,
            Pointer<Utf8>,
            Uint32,
            Uint32,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Uint8>,
            IntPtr,
          ),
          int Function(
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            int,
            Pointer<Utf8>,
            int,
            int,
            int,
            int,
            Pointer<Utf8>,
            int,
            int,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Uint8>,
            int,
          )>('upscale_pkz_ffi');
      code = scale(
        text(args.pkzPath),
        text(args.innerPath),
        text(args.destination),
        text(args.fallback),
        text(args.method),
        text(args.param),
        args.factor,
        text(args.mode),
        args.threshold,
        args.narrow,
        args.wide,
        args.screenWidth,
        text(args.device),
        args.gpuVendor,
        args.gpuDevice,
        text(args.gpuName),
        text(args.gpuBackend),
        err,
        512,
      );
    } else {
      final scale = lib.lookupFunction<
          Int32 Function(
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Uint32,
            Pointer<Utf8>,
            Uint32,
            Uint32,
            Uint32,
            Uint32,
            Pointer<Utf8>,
            Uint32,
            Uint32,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Uint8>,
            IntPtr,
          ),
          int Function(
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Utf8>,
            int,
            Pointer<Utf8>,
            int,
            int,
            int,
            int,
            Pointer<Utf8>,
            int,
            int,
            Pointer<Utf8>,
            Pointer<Utf8>,
            Pointer<Uint8>,
            int,
          )>('upscale_file_ffi');
      code = scale(
        text(args.source),
        text(args.destination),
        text(args.method),
        text(args.param),
        args.factor,
        text(args.mode),
        args.threshold,
        args.narrow,
        args.wide,
        args.screenWidth,
        text(args.device),
        args.gpuVendor,
        args.gpuDevice,
        text(args.gpuName),
        text(args.gpuBackend),
        err,
        512,
      );
    }
    if (code < 0) debugPrint('upscale file: ${err.cast<Utf8>().toDartString()}');
    return code;
  } finally {
    for (final ptr in owned) {
      malloc.free(ptr);
    }
  }
}
