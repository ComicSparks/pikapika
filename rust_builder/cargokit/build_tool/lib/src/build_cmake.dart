/// This is copied from Cargokit (which is the official way to use it currently)
/// Details: https://fzyzcjy.github.io/flutter_rust_bridge/manual/integrate/builtin

import 'dart:io';

import 'package:path/path.dart' as path;

import 'artifacts_provider.dart';
import 'builder.dart';
import 'environment.dart';
import 'options.dart';
import 'target.dart';

class BuildCMake {
  final CargokitUserOptions userOptions;

  BuildCMake({required this.userOptions});

  Future<void> build() async {
    final targetPlatform = Environment.targetPlatform;
    final target = Target.forFlutterName(Environment.targetPlatform);
    if (target == null) {
      throw Exception("Unknown target platform: $targetPlatform");
    }

    final environment = BuildEnvironment.fromEnvironment(isAndroid: false);
    final provider =
        ArtifactProvider(environment: environment, userOptions: userOptions);
    final artifacts = await provider.getArtifacts([target]);

    final libs = artifacts[target]!;

    for (final lib in libs) {
      if (lib.type == AritifactType.dylib) {
        File(lib.path)
            .copySync(path.join(Environment.outputDir, lib.finalFileName));
      }
    }
    _copyOnnxLibraries(libs);
  }

  /// ONNX Runtime 附带的动态库（如 libwebgpu_dawn.so）放进 onnx_libs，由应用的 CMake 打包。
  void _copyOnnxLibraries(List<Artifact> libs) {
    final output = Directory(path.join(Environment.outputDir, 'onnx_libs'));
    if (output.existsSync()) output.deleteSync(recursive: true);
    output.createSync(recursive: true);
    if (libs.isEmpty) return;
    final own = libs.map((lib) => lib.finalFileName).toSet();
    for (final entry in Directory(path.dirname(libs.first.path)).listSync()) {
      final name = path.basename(entry.path);
      if (own.contains(name) || !FileSystemEntity.isFileSync(entry.path)) {
        continue;
      }
      if (name.endsWith('.dll') || name.contains('.so')) {
        // ort 的 copy-dylibs 会把 DirectML.dll 做成符号链接。
        // Windows 上 Dart 的 copySync 跟不过去，会报找不到文件。
        final source = File(entry.path).resolveSymbolicLinksSync();
        File(source).copySync(path.join(output.path, name));
      }
    }
  }
}
