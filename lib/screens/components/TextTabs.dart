import 'package:flutter/material.dart';

class TextTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final double fontSize;
  final bool scrollable;
  final bool equalWidth;
  final Color? selectedColor;
  final Color? unselectedColor;
  final Color? indicatorColor;

  const TextTabs({
    Key? key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.fontSize = 15,
    this.scrollable = false,
    this.equalWidth = false,
    this.selectedColor,
    this.unselectedColor,
    this.indicatorColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gap = fontSize >= 16 ? 24.0 : 18.0;
    final scaler = MediaQuery.textScalerOf(context);
    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    final widths = labels.map((label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      return painter.width;
    }).toList();
    var left = 0.0;
    for (var i = 0; i < index && i < widths.length; i++) {
      left += widths[i] + gap;
    }
    final barLeft =
        left +
        (widths.isEmpty ? 0 : widths[index.clamp(0, widths.length - 1)]) / 2 -
        9;
    final selected = selectedColor ?? scheme.onSurface;
    final unselected = unselectedColor ?? scheme.onSurfaceVariant;
    final indicator = indicatorColor ?? scheme.primary;

    final tabs = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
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
                        color: i == index ? selected : unselected,
                      ),
                      child: Text(labels[i]),
                    ),
                  ),
                ),
            ],
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: barLeft,
            bottom: -7,
            child: Container(
              width: 18,
              height: 3,
              decoration: BoxDecoration(
                color: indicator,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );

    if (equalWidth) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final slot = labels.isEmpty ? 0.0 : width / labels.length;
          final selectedIndex = index.clamp(
            0,
            labels.isEmpty ? 0 : labels.length - 1,
          );
          return SizedBox(
            width: width,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < labels.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(i),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              textAlign: TextAlign.center,
                              style: style.copyWith(
                                color: i == index ? selected : unselected,
                              ),
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: slot * selectedIndex + slot / 2 - 9,
                  bottom: 5,
                  child: Container(
                    width: 18,
                    height: 3,
                    decoration: BoxDecoration(
                      color: indicator,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return SizedBox(
      width: double.infinity,
      child: scrollable
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: tabs)
          : Align(alignment: Alignment.centerLeft, child: tabs),
    );
  }
}

Color softDividerColor(BuildContext context) {
  return Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
}

/// Material 2 主题里 surfaceContainerHighest 会回落到 surface，标签底色会看不见。
Color softChipColor(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final highest = scheme.surfaceContainerHighest;
  if (highest != scheme.surface && highest != theme.scaffoldBackgroundColor) {
    return highest;
  }
  final alpha = theme.brightness == Brightness.dark ? 0.16 : 0.08;
  return Color.alphaBlend(
    scheme.onSurface.withValues(alpha: alpha),
    theme.scaffoldBackgroundColor,
  );
}

Widget softDivider(BuildContext context, {double indent = 16}) {
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: indent),
    child: Container(height: 0.6, color: softDividerColor(context)),
  );
}
