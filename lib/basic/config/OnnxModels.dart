import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pikapika/i18.dart';

import '../../screens/components/reader_page.dart';
import '../../screens/components/reading_session.dart';
import '../Method.dart';
import 'package:pikapika/src/rust/api/upscale.dart' as rust;
import 'spark_translate.dart';

// ---- 与应用相关的接口 ----

Future<String> _command(String request) => rust.onnxCommand(request: request);

Future<String> _load(String key) => method.loadProperty(key, '');

Future<void> _save(String key, String value) => method.saveProperty(key, value);

/// 放弃一次阅读还在排队的加工和翻译。
void endReading(String id) => method.endReading(id);

/// 处理方式或参数变了，已经取过的图要重新取。
int imageProcessEpoch = 0;

void imageProcessChanged() {
  imageProcessEpoch++;
  resetReaderPages();
  // 上色后的图和原图去字结果不同，其他方式都不受图片处理影响。
  if (imageTranslateErase == 'lama') translateChanged();
}

/// 界面文字，`{名字}` 由 `args` 替换。
String onnxText(String key, [Map<String, String> args = const {}]) {
  var text = tr('settings.onnx.$key');
  args.forEach((name, value) => text = text.replaceAll('{$name}', value));
  return text;
}

const onnxMirrorPrefix = 'https://hf-mirror.com';
const onnxSourcePrefix = 'https://huggingface.co';

String onnxPrefixKind(String prefix) {
  final value = prefix.trim();
  if (value.isEmpty || value == onnxMirrorPrefix) return 'mirror';
  if (value == onnxSourcePrefix) return 'source';
  return 'custom';
}

String onnxPrefixCaption(String prefix) {
  final value = prefix.trim().isEmpty ? onnxMirrorPrefix : prefix.trim();
  return '${onnxText('prefix_${onnxPrefixKind(value)}')}\n$value';
}

// ---- 四个应用相同 ----

class OnnxModel {
  final String id;
  final String name;
  final String kind;
  final int size;
  final int native;
  final bool fixed;
  final bool hasSam;
  final String license;
  final Map<String, dynamic> params;

  /// 第一个文件的完整路径。
  final String path;

  OnnxModel(Map<String, dynamic> map)
      : id = map['id'],
        name = map['name'],
        kind = map['kind'],
        size = map['size'],
        native = map['native'],
        fixed = map['fixed'],
        hasSam = map['hasSam'],
        license = map['license'],
        params = Map<String, dynamic>.from(map['params']),
        path = map['path'];

  bool get isUpscale => kind == 'upscale';

  bool get isProcess => kind == 'upscale' || kind == 'manga-colorization-v2' || kind == 'manga-light-colorizer';

  bool get isTranslate => kind == 'nllb-translate';
}

class OnnxCatalogItem {
  final String id;
  final String name;
  final String repo;
  final String license;
  final String kind;
  final int size;
  final bool installed;
  final bool running;
  final bool stopping;
  final int done;
  final String error;

  OnnxCatalogItem(Map<String, dynamic> map)
      : id = map['id'],
        name = map['name'],
        repo = map['repo'],
        license = map['license'],
        kind = map['kind'],
        size = map['size'],
        installed = map['installed'],
        running = map['running'],
        stopping = map['stopping'],
        done = map['done'],
        error = map['error'];
}

class OnnxState {
  final String prefix;
  final List<OnnxModel> models;
  final List<OnnxCatalogItem> catalog;

  OnnxState(Map<String, dynamic> map)
      : prefix = map['prefix'],
        models = [for (final item in map['models']) OnnxModel(Map<String, dynamic>.from(item))],
        catalog = [for (final item in map['catalog']) OnnxCatalogItem(Map<String, dynamic>.from(item))];

  OnnxModel? find(String id) {
    for (final model in models) {
      if (model.id == id) return model;
    }
    return null;
  }
}

bool _supported = false;
String _platform = '';

/// 不支持时，设置里不出现任何 ONNX 入口。
bool get onnxSupported => _supported;

/// 关于页的提示，支持时为 null。
String? get onnxNotice =>
    _supported || _platform.isEmpty ? null : onnxText('unsupported', {'platform': _platform});

/// 当前选择的模型。
String onnxModelId = '';
OnnxModel? onnxModel;

bool imageTranslate = false;
String imageTranslateModelName = '';
String imageTranslateSource = 'auto';
String imageTranslateTarget = 'zh-CN';
String imageTranslateMode = 'local';
String imageTranslateModel = '';
String imageTranslateUrl = '';
String imageTranslateKey = '';
String imageTranslateApiModel = '';
String imageTranslateDeepLKey = '';
String imageTranslateGoogleKey = '';
String imageTranslateAiKey = '';
String imageTranslateServerUrl = '';
String imageTranslateServerName = '';
String imageTranslateErase = 'white';
String imageTranslateColor = 'black';

const imageProcessCacheDefault = 3600 * 24 * 3;
int imageProcessCache = imageProcessCacheDefault;

Future<dynamic> onnxCall(String cmd, [Map<String, dynamic> args = const {}]) async =>
    jsonDecode(await _command(jsonEncode({'cmd': cmd, ...args})));

Future<OnnxState> loadOnnxState() async {
  final state = OnnxState(Map<String, dynamic>.from(await onnxCall('state')));
  onnxModel = state.find(onnxModelId);
  imageTranslateModelName = state.find(imageTranslateModel)?.name ?? '';
  _fontFiles = {
    for (final model in state.models)
      if (model.kind == 'font') model.id: model.path,
  };
  return state;
}

Future<void> loadImageProcessCache() async {
  final text = await _load('imageProcessCache');
  final seconds = int.tryParse(text) ?? imageProcessCacheDefault;
  imageProcessCache = {3600 * 24, 3600 * 24 * 3, 3600 * 24 * 7, 3600 * 24 * 30}.contains(seconds)
      ? seconds
      : imageProcessCacheDefault;
}

Future<void> cleanImageProcessCache([int? expire]) async {
  await onnxCall('cleanProcessCache', {'expire': expire ?? imageProcessCache});
}

Future<void> saveImageProcessCache(int seconds) async {
  imageProcessCache = seconds;
  await _save('imageProcessCache', '$seconds');
  await cleanImageProcessCache();
}

String imageProcessCacheLabel() => onnxText(switch (imageProcessCache) {
      86400 => 'cache_1',
      604800 => 'cache_7',
      2592000 => 'cache_30',
      _ => 'cache_3',
    });

Future<void> initOnnx() async {
  try {
    try {
      await loadImageProcessCache();
      await cleanImageProcessCache();
    } catch (_) {}
    final info = await onnxCall('info');
    _supported = info['supported'];
    _platform = info['platform'];
    if (!_supported) return;
    final text = await _load('imageProcessOnnx');
    if (text.isNotEmpty) {
      final saved = jsonDecode(text);
      onnxModelId = saved['model'] ?? '';
    }
    await loadTranslateSettings();
    await syncSparkServerUrl();
    await loadOnnxState();
  } catch (err) {
    // 初始化失败不影响应用启动，进入模型页时会显示具体错误。
    // ignore: avoid_print
    print('onnx: $err');
  }
}

Future<void> saveOnnxChoice() async {
  await _save(
    'imageProcessOnnx',
    jsonEncode({
      'model': onnxModelId,
    }),
  );
  imageProcessChanged();
}

/// 选中模型。传 null 取消选择。
Future<void> selectOnnxModel(OnnxModel? model) async {
  onnxModelId = model?.id ?? '';
  onnxModel = model;
  await saveOnnxChoice();
}

bool onnxLamaReady(OnnxState? state) => state?.find('lama-manga') != null;

String onnxSize(int bytes) => '${(bytes / 1000000).toStringAsFixed(bytes < 10000000 ? 1 : 0)} MB';

String onnxKind(String kind) {
  if (kind == 'upscale') return onnxText('kind_upscale');
  if (kind == 'comic-text-and-bubble-detector') return onnxText('kind_detect');
  if (kind == 'hayai-ocr') return onnxText('kind_ocr');
  if (kind == 'image-script-identification') return onnxText('kind_script');
  if (kind == 'lama-inpaint') return onnxText('kind_inpaint');
  if (kind == 'nllb-translate') return onnxText('kind_translate');
  if (kind == 'font') return onnxText('kind_font');
  return onnxText('kind_color');
}

bool onnxIsProcessKind(String kind) =>
    kind == 'upscale' || kind == 'manga-colorization-v2' || kind == 'manga-light-colorizer';

/// 翻译流程里的组件：检测、识别、去字。翻译模型和字库另外列。
bool onnxIsTranslatePart(String kind) =>
    !onnxIsProcessKind(kind) && kind != 'nllb-translate' && kind != 'font';

/// 变化时只重新绘制。
final ValueNotifier<int> translateStyle = ValueNotifier(0);

/// 丢掉已有的译文，重新请求。磁盘里有缓存时不会再调用翻译接口。
void translateChanged() => clearTranslatedPages();

/// 阅读页是否要翻译。和超分、图片加工互不影响。
bool get imageTranslateActive => _supported && imageTranslate;

Color? translateHexColor(String text) =>
    text.startsWith('#') ? Color(int.parse('FF${text.substring(1)}', radix: 16)) : null;

Color get translateTextColor =>
    translateHexColor(imageTranslateColor) ?? Color(imageTranslateColor == 'white' ? 0xFFFFFFFF : 0xFF000000);

/// 已下载的字库文件和已经加载的字库。
Map<String, String> _fontFiles = const {};
final Set<String> _loadedFonts = {};

/// 当前译文的字库下载过就加载，没有时用系统字体。
Future<void> loadTranslateFont() async {
  final id = onnxFontId(imageTranslateTarget);
  final path = _fontFiles[id];
  if (path == null || _loadedFonts.contains(id)) return;
  try {
    final bytes = await File(path).readAsBytes();
    await (FontLoader('onnx-$id')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    _loadedFonts.add(id);
  } catch (err) {
    // 字库坏了不影响显示译文。
    debugPrint('translate font: $err');
  }
}

String? translateFont(String target) {
  final id = onnxFontId(target);
  return _loadedFonts.contains(id) && _fontFiles.containsKey(id) ? 'onnx-$id' : null;
}

Future<void> loadTranslateSettings() async {
  final source = await _load('imageTranslateSource');
  imageTranslateSource = {'ja', 'zh', 'ko', 'en'}.contains(source) ? source : 'auto';
  final target = await _load('imageTranslateTarget');
  imageTranslateTarget = {'zh-TW', 'ja', 'ko', 'en'}.contains(target) ? target : 'zh-CN';
  final mode = await _load('imageTranslateMode');
  imageTranslateMode = {'online', 'deepl', 'google', 'spark'}.contains(mode) ? mode : 'local';
  imageTranslateModel = await _load('imageTranslateModel');
  imageTranslateUrl = await _load('imageTranslateUrl');
  imageTranslateKey = await _load('imageTranslateKey');
  imageTranslateApiModel = await _load('imageTranslateApiModel');
  imageTranslateDeepLKey = await _load('imageTranslateDeepLKey');
  imageTranslateGoogleKey = await _load('imageTranslateGoogleKey');
  imageTranslateAiKey = await _load('imageTranslateAiKey');
  imageTranslateServerUrl = await _load('imageTranslateServerUrl');
  imageTranslateServerName = await _load('imageTranslateServerName');
  final erase = await _load('imageTranslateErase');
  imageTranslateErase = {'none', 'black', 'whiteSoft', 'lama'}.contains(erase) || RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(erase) ? erase : 'white';
  final color = await _load('imageTranslateColor');
  imageTranslateColor = color == 'white' || RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color) ? color : 'black';
  imageTranslate = imageTranslateMode != 'local' || imageTranslateModel.isNotEmpty;
}

String translateModeLabel(String mode) => onnxText(switch (mode) {
      'online' => 'mode_online',
      'deepl' => 'mode_deepl',
      'google' => 'mode_google',
      'spark' => 'mode_spark',
      _ => 'mode_local',
    });

String translateEraseLabel(String erase) {
  if (erase.startsWith('#')) return erase;
  return onnxText(switch (erase) {
    'none' => 'erase_none',
    'black' => 'erase_black',
    'whiteSoft' => 'erase_white_soft',
    'lama' => 'erase_lama',
    _ => 'erase_white',
  });
}

String translateColorLabel(String color) {
  if (color == 'white') return onnxText('font_white');
  if (color.startsWith('#')) return color;
  return onnxText('font_black');
}

String onnxSlowName(String id, String kind, String name) {
  final marked = onnxMarkedName(id, name);
  if (kind == 'nllb-translate') return '$marked${onnxText('slow')}';
  if (kind == 'lama-inpaint') return '$marked${onnxText('slower')}';
  return marked;
}

/// 各接口自己的设置。没有选中的接口改了不影响译文。
const _apiSettings = {
  'imageTranslateUrl': 'online',
  'imageTranslateKey': 'online',
  'imageTranslateApiModel': 'online',
  'imageTranslateDeepLKey': 'deepl',
  'imageTranslateGoogleKey': 'google',
  'imageTranslateAiKey': 'spark',
  'imageTranslateServerUrl': 'spark',
  'imageTranslateServerName': 'spark',
};

/// 选翻译接口。`local` 加空的模型表示不翻译。
Future<void> saveTranslateChoice(String mode, String model) async {
  await _save('imageTranslateMode', mode);
  await _save('imageTranslateModel', model);
  await loadTranslateSettings();
  if (_supported) await loadOnnxState();
  translateChanged();
}

Future<void> saveTranslateSetting(String key, String value) async {
  final lama = imageTranslateErase == 'lama';
  await _save(key, value);
  await loadTranslateSettings();
  final owner = _apiSettings[key];
  if (owner != null && owner != imageTranslateMode) return;
  if (_supported) await loadOnnxState();
  final style = key == 'imageTranslateColor' ||
      (key == 'imageTranslateErase' && !lama && imageTranslateErase != 'lama');
  if (style) {
    // 涂色和字体颜色只影响绘制，译文不用重新取。
    translateStyle.value++;
  } else {
    translateChanged();
  }
}

String translateSourceLabel(String value) => onnxText(value == 'auto' ? 'source_auto' : 'source_$value');

String translateTargetLabel(String value) => onnxText(switch (value) {
      'zh-TW' => 'target_zh_tw',
      'ja' => 'target_ja',
      'ko' => 'target_ko',
      'en' => 'target_en',
      _ => 'target_zh_cn',
    });

String onnxFontId(String target) {
  switch (target) {
    case 'zh-TW':
      return 'noto-sans-cjk-tc';
    case 'ja':
      return 'noto-sans-cjk-jp';
    case 'ko':
      return 'noto-sans-cjk-kr';
    case 'en':
      return 'noto-sans';
    default:
      return 'noto-sans-cjk-sc';
  }
}

/// 当前设置下，翻译流程必须下载的项目。翻译模型本身不标星号。
bool onnxTranslateRequired(String id) {
  if (id == 'comic-text-and-bubble-detector') return true;
  if (id == 'lama-manga') return imageTranslateErase == 'lama';
  if (imageTranslateSource == 'auto' && id == 'image-script-identification') return true;
  if (id == 'hayai-ocr-v2.5-nova') return true;
  return false;
}

String onnxMarkedName(String id, String name) => onnxTranslateRequired(id) ? '$name${onnxText('required_mark')}' : name;

String onnxChoiceCaption() {
  final process = onnxModel?.name ?? onnxText('process_none');
  final translate = !imageTranslate
      ? onnxText('translate_none')
      : imageTranslateMode != 'local'
          ? translateModeLabel(imageTranslateMode)
          : (imageTranslateModelName.isEmpty ? imageTranslateModel : imageTranslateModelName);
  return '$process\n${onnxText('translate')}：$translate';
}

String onnxLicense(String license) {
  if (license.isEmpty) return '';
  final text = onnxText('license', {'name': license});
  return license.contains('NC') ? '$text（${onnxText('license_nc')}）' : text;
}

/// 当前是上色模型时，未发电且当天已满就不再请求上色。查询失败交给 Rust 拒绝。
Future<void> guardColorizeQuota() async {
  final model = onnxModel;
  if (model == null || model.isUpscale) return;
  try {
    final quota = Map<String, dynamic>.from(await onnxCall('colorizeQuota'));
    final used = (quota['used'] as num?)?.toInt() ?? 0;
    final limit = (quota['limit'] as num?)?.toInt() ?? 100;
    if (quota['pro'] != true && used >= limit) throw onnxText('colorize_quota');
  } catch (err) {
    if ('$err' == onnxText('colorize_quota')) rethrow;
  }
}

/// 未发电时显示当天已用张数。发电用户不显示。
Future<String?> loadColorizeQuotaCaption() async {
  try {
    final quota = Map<String, dynamic>.from(await onnxCall('colorizeQuota'));
    if (quota['pro'] == true) return null;
    final used = (quota['used'] as num?)?.toInt() ?? 0;
    final limit = (quota['limit'] as num?)?.toInt() ?? 100;
    return onnxText('colorize_used', {'used': '$used', 'limit': '$limit'});
  } catch (_) {
    return null;
  }
}
