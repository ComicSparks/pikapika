import 'package:flutter/material.dart';

import 'Badge.dart';

/// Marie 风格文字 tab：选中加粗，下方 20×3 指示条。颜色走当前主题。
class ShelfTextTabs extends StatelessWidget {
  final List<String> labels;
  final List<String?> badges;
  final int index;
  final ValueChanged<int> onChanged;

  const ShelfTextTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.badges = const [],
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const fontSize = 17.0;
    const gap = 28.0;
    final scaler = MediaQuery.textScalerOf(context);
    const style = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    final widths = labels.map((l) {
      final tp = TextPainter(
        text: TextSpan(text: l, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      return tp.width;
    }).toList();
    double left = 0;
    for (var i = 0; i < index && i < widths.length; i++) {
      left += widths[i] + gap;
    }
    final barLeft = left +
        (widths.isEmpty ? 0 : widths[index.clamp(0, widths.length - 1)]) / 2 -
        10;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < labels.length; i++)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i == labels.length - 1 ? 0 : gap,
                    ),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: style.copyWith(
                        color: i == index
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                      child: _tabLabel(i),
                    ),
                  ),
                ),
            ],
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: barLeft,
            bottom: -8,
            child: Container(
              width: 20,
              height: 3,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabLabel(int i) {
    final badge = i < badges.length ? badges[i] : null;
    if (badge == null) return Text(labels[i]);
    return Badged(badge: badge, child: Text(labels[i]));
  }
}
