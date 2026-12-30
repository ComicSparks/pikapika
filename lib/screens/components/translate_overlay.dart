import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../basic/config/OnnxModels.dart';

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
class TranslatedPage {
  final Size size;
  final String target;
  final List<_Block> blocks;
  String _layoutKey = '';
  List<_Placed> _layout = const [];

  TranslatedPage(this.size, this.target, this.blocks);

  /// 阅读结束或设置变化时返回的内容，不是译文。
  static bool cancelled(String text) => text == '{"cancelled":true}';

  static Future<TranslatedPage> parse(String text, String target) async {
    final map = jsonDecode(text) as Map<String, dynamic>;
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
    return TranslatedPage(
      Size(((map['width'] ?? 0) as num).toDouble(), ((map['height'] ?? 0) as num).toDouble()),
      target,
      blocks,
    );
  }

  bool _disposed = false;

  /// 放开去字的小块。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final block in blocks) {
      block.patch?.dispose();
    }
    for (final item in _layout) {
      item.text.dispose();
    }
    _layout = const [];
    _layoutKey = '';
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

/// 盖在一页图片上的译文。
class TranslateOverlay extends StatelessWidget {
  final TranslatedPage page;

  /// 图片的摆放方式，用来对齐。
  final BoxFit fit;

  const TranslateOverlay(this.page, this.fit, {super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ValueListenableBuilder(
          valueListenable: translateStyle,
          builder: (context, _, __) => CustomPaint(
            painter: _TranslatePainter(
              page,
              fit,
              imageTranslateErase,
              translateTextColor,
              translateFont(page.target),
            ),
          ),
        ),
      );
}

class _TranslatePainter extends CustomPainter {
  final TranslatedPage page;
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
