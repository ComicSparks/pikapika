import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../basic/config/ImageUpscale.dart';
import '../basic/config/OnnxModels.dart';
import '../basic/config/spark_translate.dart';
import 'components/Images.dart';
import 'components/RightClickPop.dart';

void _toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 5)));
}

Future<bool> _confirm(BuildContext context, String text) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<String?> _input(BuildContext context, String title, String value, {String? hint}) {
  final controller = TextEditingController(text: value);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(helperText: hint, helperMaxLines: 4),
        onSubmitted: (text) => Navigator.of(context).pop(text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(controller.text),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    ),
  );
}

Future<String?> _choosePrefix(BuildContext context, String current) {
  final kind = onnxPrefixKind(current);
  Widget option(String id, String title, String subtitle) => SimpleDialogOption(
        onPressed: () => Navigator.of(context).pop(id),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: kind == id ? const Icon(Icons.check) : null,
        ),
      );
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(onnxText('prefix')),
      children: [
        option('mirror', onnxText('prefix_mirror'), onnxMirrorPrefix),
        option('source', onnxText('prefix_source'), onnxSourcePrefix),
        option(
          'custom',
          onnxText('prefix_custom'),
          kind == 'custom' ? current : onnxText('prefix_hint'),
        ),
      ],
    ),
  );
}

/// 选颜色：预设，或者输入 #RRGGBB。
Future<Color?> _pickColor(BuildContext context, {required Color initial, required String title}) {
  String hex(Color color) => '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
  final controller = TextEditingController(text: hex(initial));
  var current = initial;
  const presets = [
    Colors.black,
    Color(0xFF303030),
    Color(0xFF9E9E9E),
    Color(0xFFEEEEEE),
    Colors.white,
    Color(0xFFFFF8E1),
    Color(0xFFF48FB1),
    Color(0xFFEF5350),
    Color(0xFFFFA726),
    Color(0xFF66BB6A),
    Color(0xFF42A5F5),
    Color(0xFFAB47BC),
  ];
  return showDialog<Color>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: current,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(hintText: '#RRGGBB'),
                onChanged: (text) {
                  final color = translateHexColor(text.trim());
                  if (color != null) setState(() => current = color);
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in presets)
                    GestureDetector(
                      onTap: () => setState(() {
                        current = color;
                        controller.text = hex(color);
                      }),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: hex(color) == hex(current) ? Theme.of(context).colorScheme.primary : Colors.grey,
                            width: hex(color) == hex(current) ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(current),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    ),
  );
}

/// 下载、导入和选择模型。
class OnnxModelsScreen extends StatefulWidget {
  const OnnxModelsScreen({super.key});

  @override
  State<OnnxModelsScreen> createState() => _OnnxModelsScreenState();
}

class _OnnxModelsScreenState extends State<OnnxModelsScreen> {
  OnnxState? _state;
  Object? _error;
  Timer? _timer;
  bool _importing = false;
  String? _quota;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      await loadTranslateSettings();
      await syncSparkServerUrl();
      await loadImageProcessCache();
      final state = await loadOnnxState();
      final quota = await loadColorizeQuotaCaption();
      if (!mounted) return;
      setState(() {
        _state = state;
        _quota = quota;
        _error = null;
      });
      final running = state.catalog.any((item) => item.running);
      if (!running) {
        _timer?.cancel();
        _timer = null;
      } else {
        _timer ??= Timer.periodic(const Duration(milliseconds: 500), (_) => _refresh());
      }
    } catch (err) {
      _timer?.cancel();
      _timer = null;
      if (mounted) setState(() => _error = err);
    }
  }

  Future<void> _download(OnnxCatalogItem item) async {
    var repo = '';
    if (item.license.contains('NC')) {
      final typed = await _input(context, onnxText('repo_ask'), '', hint: onnxText('repo_hint'));
      if (typed == null || !mounted) return;
      repo = typed.trim();
      if (repo != item.repo) {
        _toast(context, onnxText('repo_mismatch'));
        return;
      }
    }
    await _run('download', {'id': item.id, 'repo': repo});
  }

  Future<bool> _run(String cmd, [Map<String, dynamic> args = const {}]) async {
    var ok = true;
    try {
      await onnxCall(cmd, args);
    } catch (err) {
      ok = false;
      if (mounted) _toast(context, errorText(err));
    }
    await _refresh();
    return ok;
  }

  Future<void> _import({required bool translate}) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: true,
      dialogTitle: onnxText(translate ? 'import_translate' : 'import'),
    );
    final paths = [for (final file in picked?.files ?? const <PlatformFile>[]) if (file.path != null) file.path!];
    if (paths.isEmpty || !mounted) return;
    setState(() => _importing = true);
    final ok = await _run(translate ? 'importTranslate' : 'import', {'paths': paths, 'name': ''});
    if (Platform.isAndroid || Platform.isIOS) {
      // 手机上选文件会先复制一份到缓存目录，模型很大，用完就删。
      await FilePicker.platform.clearTemporaryFiles();
    }
    if (!mounted) return;
    setState(() => _importing = false);
    if (ok) _toast(context, onnxText('imported'));
  }

  Future<void> _select(OnnxModel? model) async {
    await selectOnnxModel(model);
    if (model != null) {
      await useOnnxProcessEngine();
    } else {
      await stopOnnxProcessEngine();
    }
    if (mounted) setState(() {});
  }

  Future<void> _rename(OnnxModel model) async {
    final name = await _input(context, onnxText('rename'), model.name);
    if (name != null) await _run('rename', {'id': model.id, 'name': name});
  }

  Future<void> _delete(OnnxModel model) async {
    if (!await _confirm(context, onnxText('delete_ask', {'name': model.name}))) return;
    if (await _run('delete', {'id': model.id}) && model.id == onnxModelId) await _select(null);
    if (model.id == imageTranslateModel) {
      await saveTranslateSetting('imageTranslateModel', '');
      if (mounted) setState(() {});
    }
  }

  Future<void> _editPrefix() async {
    final current = _state?.prefix ?? '';
    final choice = await _choosePrefix(context, current);
    if (choice == null || !mounted) return;
    if (choice == 'mirror') {
      await _run('prefix', {'value': onnxMirrorPrefix});
      return;
    }
    if (choice == 'source') {
      await _run('prefix', {'value': onnxSourcePrefix});
      return;
    }
    final value = await _input(
      context,
      onnxText('prefix_custom'),
      onnxPrefixKind(current) == 'custom' ? current : '',
      hint: onnxText('prefix_hint'),
    );
    if (value != null) await _run('prefix', {'value': value});
  }

  Future<void> _pickSetting(String title, String current, List<(String, String)> options, String key) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final option in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option.$1),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(option.$2),
                trailing: current == option.$1 ? const Icon(Icons.check) : null,
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    if (key == 'imageProcessCache') {
      await saveImageProcessCache(int.parse(picked));
      if (mounted) setState(() {});
      return;
    }
    await saveTranslateSetting(key, picked);
    if (mounted) setState(() {});
  }

  /// 选翻译接口，或者一个已安装的本地模型。组件没下载全时提示还缺哪些。
  Future<void> _selectTranslate(String mode, String model) async {
    if (!await _ensureTranslateReady(mode: mode, model: model)) return;
    await saveTranslateChoice(mode, model);
    if (mounted) setState(() {});
  }

  Widget _choice(String title, bool selected, VoidCallback onTap) => ListTile(
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? Theme.of(context).colorScheme.primary : null,
        ),
        title: Text(title),
        onTap: onTap,
      );

  Widget _online(String mode, String title) => _choice(
        onnxText(title),
        imageTranslateMode == mode,
        () => _selectTranslate(mode, imageTranslateModel),
      );

  /// 各接口的设置，不管选的是哪个都列出来。
  List<Widget> _apiSettings() => [
        _configTile(
          icon: Icons.link,
          title: '${onnxText('mode_online')} · ${onnxText('online_url')}',
          subtitle: imageTranslateUrl.isEmpty ? onnxText('online_hint') : imageTranslateUrl,
          onTap: () => _editText(onnxText('online_url'), 'imageTranslateUrl', imageTranslateUrl),
        ),
        _configTile(
          icon: Icons.key,
          title: '${onnxText('mode_online')} · ${onnxText('online_key')}',
          subtitle: imageTranslateKey.isEmpty ? '' : '••••',
          onTap: () => _editText(onnxText('online_key'), 'imageTranslateKey', imageTranslateKey),
        ),
        _configTile(
          icon: Icons.smart_toy_outlined,
          title: '${onnxText('mode_online')} · ${onnxText('online_model')}',
          subtitle: imageTranslateApiModel,
          onTap: () => _editText(onnxText('online_model'), 'imageTranslateApiModel', imageTranslateApiModel),
        ),
        _configTile(
          icon: Icons.key,
          title: onnxText('deepl_key'),
          subtitle: imageTranslateDeepLKey.isEmpty ? '' : '••••',
          onTap: () => _editText(onnxText('deepl_key'), 'imageTranslateDeepLKey', imageTranslateDeepLKey),
        ),
        _configTile(
          icon: Icons.key,
          title: onnxText('google_key'),
          subtitle: imageTranslateGoogleKey.isEmpty ? '' : '••••',
          onTap: () => _editText(onnxText('google_key'), 'imageTranslateGoogleKey', imageTranslateGoogleKey),
        ),
      ];

  Widget _configTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      onTap: onTap,
    );
  }

  Future<bool> _ensureTranslateReady({required String mode, required String model}) async {
    try {
      await onnxCall('translateMissing', {
        'source': imageTranslateSource,
        'target': imageTranslateTarget,
        'mode': mode,
        'model': model,
        'url': mode == 'online' ? (imageTranslateUrl.isEmpty ? 'https://local.check' : imageTranslateUrl) : imageTranslateUrl,
        'apiModel': mode == 'online' ? (imageTranslateApiModel.isEmpty ? 'check' : imageTranslateApiModel) : imageTranslateApiModel,
        // 选方式时只检查下载。密钥可以选完再填，真正翻译时再检查。
        'key': 'check',
        'erase': imageTranslateErase,
      });
      return true;
    } catch (err) {
      if (!mounted) return false;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(onnxText('translate_need_title')),
          content: Text(errorText(err)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      );
      return false;
    }
  }

  Future<void> _pickFontColor() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(onnxText('font_color')),
        children: [
          for (final option in [
            ('black', onnxText('font_black')),
            ('white', onnxText('font_white')),
            ('custom', onnxText('font_custom')),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option.$1),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(option.$2),
                trailing: (option.$1 == 'custom' ? imageTranslateColor.startsWith('#') : imageTranslateColor == option.$1)
                    ? const Icon(Icons.check)
                    : null,
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    if (picked != 'custom') {
      await saveTranslateSetting('imageTranslateColor', picked);
      if (mounted) setState(() {});
      return;
    }
    if (!mounted) return;
    final initial = imageTranslateColor.startsWith('#')
        ? Color(int.parse('FF${imageTranslateColor.substring(1)}', radix: 16))
        : Colors.black;
    final color = await _pickColor(context, initial: initial, title: onnxText('font_custom'));
    if (color == null) return;
    final hex = '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    await saveTranslateSetting('imageTranslateColor', hex);
    if (mounted) setState(() {});
  }

  Future<void> _pickErase() async {
    final current = imageTranslateErase.startsWith('#') ? 'custom' : imageTranslateErase;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(onnxText('erase')),
        children: [
          for (final option in [
            ('none', onnxText('erase_none')),
            ('white', onnxText('erase_white')),
            ('black', onnxText('erase_black')),
            ('whiteSoft', onnxText('erase_white_soft')),
            ('custom', onnxText('erase_custom')),
            ('lama', onnxText('erase_lama')),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option.$1),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(option.$2),
                trailing: current == option.$1 ? const Icon(Icons.check) : null,
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    if (picked == 'lama' && !await _ensureLamaReady()) return;
    if (picked != 'custom') {
      await saveTranslateSetting('imageTranslateErase', picked);
      if (mounted) setState(() {});
      return;
    }
    if (!mounted) return;
    final initial = imageTranslateErase.startsWith('#')
        ? Color(int.parse('FF${imageTranslateErase.substring(1)}', radix: 16))
        : Colors.white;
    final color = await _pickColor(context, initial: initial, title: onnxText('erase_custom'));
    if (color == null) return;
    final hex = '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    await saveTranslateSetting('imageTranslateErase', hex);
    if (mounted) setState(() {});
  }


  Future<bool> _ensureLamaReady() async {
    if (onnxLamaReady(_state)) return true;
    if (!mounted) return false;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(onnxText('translate_need_title')),
        content: Text(onnxText('lama_need')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    );
    return false;
  }

  Future<void> _pickCache() async {
    await _pickSetting(onnxText('cache'), '$imageProcessCache', [
      ('${3600 * 24}', onnxText('cache_1')),
      ('${3600 * 24 * 3}', onnxText('cache_3')),
      ('${3600 * 24 * 7}', onnxText('cache_7')),
      ('${3600 * 24 * 30}', onnxText('cache_30')),
    ], 'imageProcessCache');
  }

  Future<void> _clearCache() async {
    if (!await _confirm(context, onnxText('cache_clear_ask'))) return;
    try {
      await cleanImageProcessCache(0);
      if (mounted) _toast(context, onnxText('cache_cleared'));
    } catch (err) {
      if (mounted) _toast(context, errorText(err));
    }
  }

  Future<void> _editText(String title, String key, String value) async {
    final next = await _input(context, title, value);
    if (next == null) return;
    await saveTranslateSetting(key, next.trim());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      rightClickPop(child: _buildScreen(context), context: context, canPop: true);

  Widget _buildScreen(BuildContext context) {
    final state = _state;
    final processModels = state?.models.where((model) => model.isProcess).toList() ?? const <OnnxModel>[];
    final translateModels = state?.models.where((model) => model.isTranslate).toList() ?? const <OnnxModel>[];
    return Scaffold(
      appBar: AppBar(title: Text(onnxText('title'))),
      body: state == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(padding: const EdgeInsets.all(24), child: Text(errorText(_error!))),
            )
          : SafeArea(
              child: ListView(
                children: [
                  if (_importing) ...[
                    const LinearProgressIndicator(),
                    ListTile(title: Text(onnxText('importing'))),
                  ],
                  _label(onnxText('section_process')),
                  ListTile(
                    leading: Icon(
                      onnxModelId.isEmpty ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: onnxModelId.isEmpty ? Theme.of(context).colorScheme.primary : null,
                    ),
                    title: Text(onnxText('process_none')),
                    onTap: () => _select(null),
                  ),
                  if (processModels.isEmpty)
                    ListTile(title: Text(onnxText('installed_empty')), subtitle: Text(onnxText('import_hint'))),
                  for (final model in processModels) _model(model),
                  for (final item in state.catalog)
                    if (!item.installed && onnxIsProcessKind(item.kind)) _catalog(item),
                  ListTile(
                    leading: const Icon(Icons.file_open_outlined),
                    title: Text(onnxText('import')),
                    subtitle: Text(onnxText('import_hint')),
                    onTap: _importing ? null : () => _import(translate: false),
                  ),
                  if (_quota != null) _hint(_quota!),
                  _label(onnxText('section_translate')),
                  _choice(onnxText('translate_none'), !imageTranslate, () async {
                    await saveTranslateChoice('local', '');
                    if (mounted) setState(() {});
                  }),
                  _online('online', 'mode_online'),
                  _online('deepl', 'mode_deepl'),
                  _online('google', 'mode_google'),
                  _online('spark', 'mode_spark'),
                  for (final model in translateModels)
                    _choice(
                      onnxSlowName(model.id, model.kind, model.name),
                      imageTranslateMode == 'local' && model.id == imageTranslateModel,
                      () => _selectTranslate('local', model.id),
                    ),
                  _label(onnxText('section_api')),
                  ..._apiSettings(),
                  SparkTranslateSettings(onChanged: () {
                    if (mounted) setState(() {});
                  }),
                  _label(onnxText('section_model')),
                  for (final model in translateModels) _model(model),
                  for (final item in state.catalog)
                    if (!item.installed && item.kind == 'nllb-translate') _catalog(item),
                  ListTile(
                    leading: const Icon(Icons.file_open_outlined),
                    title: Text(onnxText('import_translate')),
                    subtitle: Text(onnxText('import_translate_hint')),
                    onTap: _importing ? null : () => _import(translate: true),
                  ),
                  _label(onnxText('section_parts')),
                  for (final model in state.models)
                    if (onnxIsTranslatePart(model.kind)) _model(model),
                  for (final item in state.catalog)
                    if (!item.installed && onnxIsTranslatePart(item.kind)) _catalog(item),
                  _label(onnxText('section_font')),
                  _hint(onnxText('font_hint')),
                  for (final model in state.models)
                    if (model.kind == 'font') _model(model),
                  for (final item in state.catalog)
                    if (!item.installed && item.kind == 'font') _catalog(item),
                  _label(onnxText('section_settings')),
                  ListTile(
                    leading: const Icon(Icons.link),
                    title: Text(onnxText('prefix')),
                    subtitle: Text(onnxPrefixCaption(state.prefix)),
                    onTap: _editPrefix,
                  ),
                  ListTile(
                    leading: const Icon(Icons.translate),
                    title: Text(onnxText('source')),
                    subtitle: Text(translateSourceLabel(imageTranslateSource)),
                    onTap: () => _pickSetting(onnxText('source'), imageTranslateSource, [
                      ('auto', onnxText('source_auto')),
                      ('ja', onnxText('source_ja')),
                      ('zh', onnxText('source_zh')),
                      ('ko', onnxText('source_ko')),
                      ('en', onnxText('source_en')),
                    ], 'imageTranslateSource'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.g_translate),
                    title: Text(onnxText('target')),
                    subtitle: Text(translateTargetLabel(imageTranslateTarget)),
                    onTap: () => _pickSetting(onnxText('target'), imageTranslateTarget, [
                      ('zh-CN', onnxText('target_zh_cn')),
                      ('zh-TW', onnxText('target_zh_tw')),
                      ('ja', onnxText('target_ja')),
                      ('ko', onnxText('target_ko')),
                      ('en', onnxText('target_en')),
                    ], 'imageTranslateTarget'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.format_color_fill),
                    title: Text(onnxText('erase')),
                    subtitle: Text(translateEraseLabel(imageTranslateErase)),
                    onTap: _pickErase,
                  ),
                  ListTile(
                    leading: const Icon(Icons.format_color_text),
                    title: Text(onnxText('font_color')),
                    subtitle: Text(translateColorLabel(imageTranslateColor)),
                    onTap: _pickFontColor,
                  ),
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: Text(onnxText('cache')),
                    subtitle: Text(imageProcessCacheLabel()),
                    onTap: _pickCache,
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: Text(onnxText('cache_clear')),
                    onTap: _clearCache,
                  ),
                  _label(onnxText('section_upscale')),
                  ...imageUpscaleSettingTiles(context, () {
                    if (mounted) setState(() {});
                  }),
                  _label(onnxText('settings_note_title')),
                  for (final section in const [
                    ('note_mark_title', 'note_mark'),
                    ('note_download_title', 'note_download'),
                    ('note_mode_title', 'note_mode'),
                    ('note_erase_title', 'note_erase'),
                    ('note_device_title', 'note_device'),
                    ('note_rename_title', 'note_rename'),
                  ]) ...[
                    _label(onnxText(section.$1)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Text(onnxText(section.$2)),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      );

  /// 已安装的一项。只有图片加工在这里选用，翻译模型在「翻译接口」里选。
  Widget _model(OnnxModel model) {
    final details = [
      onnxKind(model.kind),
      if (model.isUpscale) '${model.native}×',
      onnxSize(model.size),
      if (model.license.isNotEmpty) onnxLicense(model.license),
    ];
    final selected = model.isProcess && model.id == onnxModelId;
    return ListTile(
      leading: Icon(
        model.isProcess
            ? (selected ? Icons.radio_button_checked : Icons.radio_button_off)
            : Icons.notes_outlined,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(onnxSlowName(model.id, model.kind, model.name)),
      subtitle: Text(details.join(' · ')),
      onTap: model.isProcess ? () => _select(model) : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (model.isProcess)
            IconButton(
              tooltip: onnxText('params'),
              icon: const Icon(Icons.tune),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => OnnxParamsScreen(model: model)),
                );
                await _refresh();
              },
            ),
          PopupMenuButton<void Function()>(
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              PopupMenuItem(value: () => _rename(model), child: Text(onnxText('rename'))),
              PopupMenuItem(value: () => _delete(model), child: Text(onnxText('delete'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _catalog(OnnxCatalogItem item) {
    final started = item.running || item.done > 0;
    return ListTile(
      leading: const Icon(Icons.cloud_download_outlined),
      title: Text(onnxSlowName(item.id, item.kind, item.name)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${onnxKind(item.kind)} · ${onnxSize(item.size)} · ${onnxLicense(item.license)}'),
          if (!item.license.contains('NC')) Text(item.repo),
          if (started) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: item.size == 0 ? null : (item.done / item.size).clamp(0.0, 1.0)),
            const SizedBox(height: 4),
            Text('${onnxSize(item.done)} / ${onnxSize(item.size)}'),
          ],
          if (item.error.isNotEmpty)
            Text(item.error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (started && !item.running)
            IconButton(
              tooltip: onnxText('discard'),
              onPressed: () => _run('discard', {'id': item.id}),
              icon: const Icon(Icons.delete_outline),
            ),
          TextButton(
            onPressed: item.stopping
                ? null
                : () => item.running ? _run('cancel', {'id': item.id}) : _download(item),
            child: Text(onnxText(
              item.stopping
                  ? 'stopping'
                  : item.running
                      ? 'cancel'
                      : started
                          ? 'resume'
                          : 'download',
            )),
          ),
        ],
      ),
    );
  }
}

/// 一个模型的参数，改完立即保存。
class OnnxParamsScreen extends StatefulWidget {
  final OnnxModel model;

  const OnnxParamsScreen({required this.model, super.key});

  @override
  State<OnnxParamsScreen> createState() => _OnnxParamsScreenState();
}

class _OnnxParamsScreenState extends State<OnnxParamsScreen> {
  late OnnxModel _model = widget.model;

  Map<String, dynamic> get _params => _model.params;

  Future<void> _send(String cmd, Map<String, dynamic> args) async {
    try {
      await onnxCall(cmd, {'id': _model.id, ...args});
      if (_model.id == onnxModelId) imageProcessChanged();
    } catch (err) {
      if (mounted) _toast(context, errorText(err));
    }
    try {
      // 以保存后的值为准，超出范围的输入会被修正。
      final saved = (await loadOnnxState()).find(_model.id);
      if (mounted && saved != null) setState(() => _model = saved);
    } catch (_) {}
  }

  void _set(String key, dynamic value) {
    setState(() => _params[key] = value);
    _send('params', {'params': _params});
  }

  @override
  Widget build(BuildContext context) =>
      rightClickPop(child: _buildScreen(context), context: context, canPop: true);

  Widget _buildScreen(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_model.name)),
      body: SafeArea(
        child: ListView(
          children: [
            if (_model.isUpscale) ...[
              _factor(),
              if (!_model.fixed) _choice('tile', 'tile_hint', const [0, 128, 192, 256, 384, 512]),
              _toggle('signed', 'signed_hint'),
            ] else ...[
              _choice('size', 'size_hint', const [384, 512, 576, 640, 768, 896, 1024]),
              _toggle('keep_luma', 'keep_luma_hint'),
              _toggle('skip_color', null),
              if (_model.hasSam) _toggle('sam', 'sam_hint'),
            ],
            const Divider(),
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(onnxText('reset')),
              onTap: () => _send('reset', const {}),
            ),
          ],
        ),
      ),
    );
  }

  Widget _factor() {
    final value = (_params['factor'] as num).toDouble().clamp(1.0, 5.0);
    return ListTile(
      title: Text('${onnxText('factor')}：${value.toStringAsFixed(1)}×'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Slider(
            min: 1,
            max: 5,
            divisions: 40,
            value: value,
            label: value.toStringAsFixed(1),
            onChanged: (next) => setState(() => _params['factor'] = next),
            onChangeEnd: (next) => _set('factor', double.parse(next.toStringAsFixed(1))),
          ),
          Text(onnxText('native', {'n': '${_model.native}'})),
        ],
      ),
    );
  }

  Widget _choice(String key, String hint, List<int> values) {
    final current = (_params[key] as num).toInt();
    String label(int value) => value == 0 ? onnxText('tile_off') : '$value';
    return ListTile(
      title: Text(onnxText(key)),
      subtitle: Text(onnxText(hint)),
      trailing: DropdownButton<int>(
        value: current,
        underline: const SizedBox.shrink(),
        items: [
          for (final value in {...values, current}.toList()..sort())
            DropdownMenuItem(value: value, child: Text(label(value))),
        ],
        onChanged: (value) {
          if (value != null) _set(key, value);
        },
      ),
    );
  }

  Widget _toggle(String key, String? hint) {
    return SwitchListTile(
      title: Text(onnxText(key)),
      subtitle: hint == null ? null : Text(onnxText(hint)),
      value: _params[key] == true,
      onChanged: (value) => _set(key, value),
    );
  }
}
