import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'OnnxModels.dart';

const sparkServerIds = <String>[
  'ORI',
  'jdtvmstd22deytdzenvydyil3e0jkxfu',
  'mek5hrs65poai2eqjjofqr7ynu0nxkqx',
  '6h2odtaft7fuvssx6v5b73pwie0dfgvm',
  'ilsfsfkt75kp2nnfievnqcjmza0ooksc',
  'wuwjgjgautzqf6ybwmma6e2pw40iilcy',
  'phuto27lxoqo4skduakcs4siwu0ffwoh',
  '4sfkal33ch44fle6u6smhwufri0cmgnv',
];

const sparkDefaultServerId = 'ORI';

String sparkServerUrl(String name) {
  switch (name) {
    case '':
    case 'ORI':
    case 'ori':
      return 'https://ele.comicsparks.work/';
    case 'jdtvmstd22deytdzenvydyil3e0jkxfu':
      return 'https://jdtvmstd22deytdzenvydyil3e0jkxfu.lambda-url.ap-east-1.on.aws/';
    case 'mek5hrs65poai2eqjjofqr7ynu0nxkqx':
      return 'https://mek5hrs65poai2eqjjofqr7ynu0nxkqx.lambda-url.ap-east-1.on.aws/';
    case '6h2odtaft7fuvssx6v5b73pwie0dfgvm':
      return 'https://6h2odtaft7fuvssx6v5b73pwie0dfgvm.lambda-url.us-west-2.on.aws/';
    case 'ilsfsfkt75kp2nnfievnqcjmza0ooksc':
      return 'https://ilsfsfkt75kp2nnfievnqcjmza0ooksc.lambda-url.us-west-2.on.aws/';
    case 'wuwjgjgautzqf6ybwmma6e2pw40iilcy':
      return 'https://wuwjgjgautzqf6ybwmma6e2pw40iilcy.lambda-url.us-west-2.on.aws/';
    case 'phuto27lxoqo4skduakcs4siwu0ffwoh':
      return 'https://phuto27lxoqo4skduakcs4siwu0ffwoh.lambda-url.ap-northeast-1.on.aws/';
    case '4sfkal33ch44fle6u6smhwufri0cmgnv':
      return 'https://4sfkal33ch44fle6u6smhwufri0cmgnv.lambda-url.ap-northeast-1.on.aws/';
  }
  final parts = name.split('|');
  if (parts.length == 2 &&
      RegExp(r'^[a-z0-9]+$').hasMatch(parts[0]) &&
      RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)+$').hasMatch(parts[1])) {
    return 'https://${parts[0]}.lambda-url.${parts[1]}.on.aws/';
  }
  return 'https://ele.comicsparks.work/';
}

String sparkServerIdFromUrl(String url) {
  final normalized = url.replaceAll(RegExp(r'/+$'), '');
  if (normalized.isEmpty) return '';
  for (final id in sparkServerIds) {
    if (sparkServerUrl(id).replaceAll(RegExp(r'/+$'), '') == normalized) return id;
  }
  return '';
}

Future<String> syncSparkServerUrl() async {
  await loadTranslateSettings();
  var name = imageTranslateServerName;
  if (name.isEmpty) {
    name = sparkServerIdFromUrl(imageTranslateServerUrl);
  }
  if (name.isEmpty && imageTranslateServerUrl.trim().isNotEmpty) {
    return imageTranslateServerUrl;
  }
  if (name.isEmpty) name = sparkDefaultServerId;
  final url = sparkServerUrl(name);
  if (imageTranslateServerName != name) {
    await saveTranslateSetting('imageTranslateServerName', name);
  }
  if (imageTranslateServerUrl != url) {
    await saveTranslateSetting('imageTranslateServerUrl', url);
  }
  return url;
}

String sparkErrorText(Object err) {
  final text = err.toString();
  if (text.contains('ORDER_ALREADY_USED') || text.contains('订单已被使用')) {
    return '这个发电码已经用于会员，不能再兑 AI 点。发电码不可叠加。';
  }
  if (text.contains('AI_KEY_EXPIRED')) {
    return 'ai_key 已过期，只能查余量，不能翻译。';
  }
  if (text.contains('AI_BALANCE_INSUFFICIENT')) {
    return 'AI 点余额不足。';
  }
  if (text.contains('AI_KEY_INVALID')) {
    return 'ai_key 无效。';
  }
  return text.replaceFirst('Exception: ', '');
}

Future<Map<String, dynamic>> sparkPost(String path, Map<String, dynamic> body) async {
  final base = (await syncSparkServerUrl()).replaceAll(RegExp(r'/+$'), '');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.postUrl(Uri.parse('$base$path'));
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close().timeout(const Duration(seconds: 30));
    final raw = await response.transform(utf8.decoder).join();
    final payload = jsonDecode(raw);
    if (payload is! Map<String, dynamic>) {
      throw Exception('接口返回无法解析');
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || payload['ok'] != true) {
      final error = payload['error'];
      if (error is Map) {
        throw Exception('${error['code'] ?? ''} ${error['message'] ?? ''}'.trim());
      }
      throw Exception(raw);
    }
    final data = payload['data'];
    if (data is! Map<String, dynamic>) {
      throw Exception('接口没有返回数据');
    }
    return data;
  } finally {
    client.close(force: true);
  }
}

class SparkTranslateSettings extends StatefulWidget {
  const SparkTranslateSettings({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<SparkTranslateSettings> createState() => _SparkTranslateSettingsState();
}

class _SparkTranslateSettingsState extends State<SparkTranslateSettings> {
  Timer? _timer;
  bool _busy = false;
  String _serverName = sparkDefaultServerId;
  String _message = '';
  int _balance = 0;
  int _granted = 0;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _boot();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refreshBalance(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _boot() async {
    await syncSparkServerUrl();
    if (!mounted) return;
    setState(() => _serverName = imageTranslateServerName.isEmpty ? sparkDefaultServerId : imageTranslateServerName);
    if (imageTranslateAiKey.isNotEmpty) {
      await _refreshBalance(silent: true);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await action();
    } catch (err) {
      if (mounted) setState(() => _message = sparkErrorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
      widget.onChanged();
    }
  }

  Future<void> _bind() async {
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ai_key 或发电码'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入 ai_key，或输入发电码兑换、查询'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('确定')),
        ],
      ),
    );
    if (input == null || input.isEmpty) return;
    await _run(() async {
      if (input.startsWith('aik_')) {
        final data = await sparkPost('/api/ai/balance', {'ai_key': input});
        await saveTranslateSetting('imageTranslateAiKey', input);
        _applyBalance(data);
        _message = '已绑定这个 ai_key。';
        return;
      }
      final data = await sparkPost('/api/ai/redeem', {'order_number': input, 'username': ''});
      final key = (data['ai_key'] ?? '').toString();
      if (key.isEmpty) throw Exception('没有得到 ai_key');
      await saveTranslateSetting('imageTranslateAiKey', key);
      _applyBalance(data);
      _message = data['created'] == true ? '兑换成功，已更换绑定的 ai_key。' : '已查询到这枚发电码的 ai_key，并更换绑定。';
    });
  }

  Future<void> _refreshBalance({bool silent = false}) async {
    if (imageTranslateAiKey.isEmpty) return;
    Future<void> work() async {
      final data = await sparkPost('/api/ai/balance', {'ai_key': imageTranslateAiKey});
      _applyBalance(data);
      if (!silent) _message = '余额已更新。';
    }
    if (silent) {
      try {
        await work();
        if (mounted) setState(() {});
      } catch (_) {}
      return;
    }
    await _run(work);
  }

  void _applyBalance(Map<String, dynamic> data) {
    _balance = (data['balance'] as num?)?.toInt() ?? 0;
    _granted = (data['granted_tokens'] as num?)?.toInt() ?? 0;
    _expired = data['expired'] == true;
  }

  Future<void> _chooseLine() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择 Ai 点翻译线路'),
        children: [
          for (final id in sparkServerIds)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, id),
              child: Text(id),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await saveTranslateSetting('imageTranslateServerName', picked);
    await saveTranslateSetting('imageTranslateServerUrl', sparkServerUrl(picked));
    if (!mounted) return;
    setState(() => _serverName = picked);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = _granted <= 0 ? 0.0 : (_balance / _granted).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: const Text('Ai点翻译线路'),
          subtitle: Text(_serverName),
          onTap: _busy ? null : _chooseLine,
        ),
        ListTile(
          title: const Text('输入 ai_key 或发电码'),
          subtitle: const Text('成功后更换当前绑定'),
          onTap: _busy ? null : _bind,
        ),
        ListTile(
          title: const Text('当前 ai_key'),
          subtitle: Text(imageTranslateAiKey.isEmpty ? '还没有绑定' : imageTranslateAiKey),
          trailing: imageTranslateAiKey.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: imageTranslateAiKey));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制 ai_key')));
                    }
                  },
                ),
        ),
        ListTile(
          title: const Text('刷新余额'),
          subtitle: Text(imageTranslateAiKey.isEmpty
              ? '绑定后显示剩余点数'
              : '剩余 $_balance / 发放 $_granted${_expired ? '，已过期，不能翻译' : ''}'),
          onTap: _busy || imageTranslateAiKey.isEmpty ? null : () => _refreshBalance(),
        ),
        if (imageTranslateAiKey.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: LinearProgressIndicator(value: ratio),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            '使用发电码兑换ai点，按用量扣点。\n延长发电时间的发电码不能再兑换ai点，反之亦然。\n发电时间和ai点各自计点，ai点比其他翻译接口性价比更高。',
          ),
        ),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(_message),
          ),
      ],
    );
  }
}
