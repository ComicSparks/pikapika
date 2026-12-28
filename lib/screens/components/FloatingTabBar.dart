import 'package:flutter/material.dart';

class FloatingTabItem {
  final String label;
  final Widget icon;
  final Widget activeIcon;

  const FloatingTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

/// Marie 风格悬浮胶囊底栏：只复用形状与动效，颜色走当前主题底栏配色。
class FloatingTabBar extends StatelessWidget {
  final List<FloatingTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  static const double height = 54;
  static const double _item = 68;
  static const double _inset = 10;

  /// 内容底部应留出的高度，避免被悬浮胶囊挡住。
  static double reserved(BuildContext context) =>
      height + 16 + MediaQuery.paddingOf(context).bottom;

  const FloatingTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nav = theme.bottomNavigationBarTheme;
    final dark = theme.brightness == Brightness.dark;
    final bg = nav.backgroundColor ?? theme.cardColor;
    final selected = nav.selectedItemColor ?? theme.primaryColor;
    final unselected = nav.unselectedItemColor ?? theme.unselectedWidgetColor;
    final hairline = theme.dividerColor;
    final selectedBg = selected.withValues(alpha: dark ? .28 : .16);
    final width = _inset * 2 + _item * items.length;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: hairline, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .35 : .08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            left: _inset - 1 + _item * index,
            top: 6,
            bottom: 6,
            width: _item,
            child: Container(
              decoration: BoxDecoration(
                color: selectedBg,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _inset - 1),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: SizedBox(
                      width: _item,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconTheme(
                            data: IconThemeData(
                              size: 20,
                              color: i == index ? selected : unselected,
                            ),
                            child: i == index ? items[i].activeIcon : items[i].icon,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            items[i].label,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.2,
                              fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                              color: i == index ? selected : unselected,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 列表用它给底部留出可滚动空隙，内容本身仍铺到屏幕底，从胶囊下面穿过。
class FloatingTabScope extends InheritedWidget {
  final double bottomInset;

  const FloatingTabScope({
    super.key,
    required this.bottomInset,
    required super.child,
  });

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FloatingTabScope>()?.bottomInset ??
      0;

  @override
  bool updateShouldNotify(FloatingTabScope oldWidget) =>
      bottomInset != oldWidget.bottomInset;
}

/// Marie 的壳层：内容铺满，胶囊叠在底部，不占用 bottomNavigationBar。
Scaffold floatingTabShell({
  required BuildContext context,
  required Widget body,
  required List<FloatingTabItem> items,
  required int index,
  required ValueChanged<int> onChanged,
}) {
  return Scaffold(
    resizeToAvoidBottomInset: false,
    body: Stack(
      children: [
        Positioned.fill(
          child: FloatingTabScope(
            bottomInset: FloatingTabBar.reserved(context),
            child: body,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 10 + MediaQuery.paddingOf(context).bottom,
          child: Center(
            child: FloatingTabBar(
              items: items,
              index: index,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    ),
  );
}
