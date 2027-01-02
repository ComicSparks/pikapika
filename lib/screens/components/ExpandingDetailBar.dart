import 'package:flutter/material.dart';

/// 详情标题栏：默认一行，滚动后标题淡入。栏高固定，不挤动下面的内容。
class ExpandingDetailBar extends StatelessWidget {
  final bool expanded;
  final Widget title;
  final List<Widget> actions;

  const ExpandingDetailBar({
    Key? key,
    required this.expanded,
    required this.title,
    this.actions = const [],
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = theme.appBarTheme.backgroundColor ?? scheme.surface;
    final fg = theme.appBarTheme.foregroundColor ?? scheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: bg,
          child: Padding(
            padding: EdgeInsets.only(top: detailTopInset(context)),
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back, color: fg),
                  ),
                  const Spacer(),
                  IconTheme(
                    data: IconThemeData(color: fg),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: actions,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
        IgnorePointer(
          ignoring: !expanded,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            opacity: expanded ? 1 : 0,
            child: Material(
              color: bg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DefaultTextStyle(
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: fg,
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: title,
                      ),
                    ),
                  ),
                  Container(height: 0.6, color: scheme.outlineVariant),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

const double detailTitleRevealOffset = 72;

double detailTopInset(BuildContext context) {
  final media = MediaQuery.of(context);
  final top = media.viewPadding.top > media.padding.top
      ? media.viewPadding.top
      : media.padding.top;
  return top;
}

double detailBarCollapsedHeight(BuildContext context) =>
    detailTopInset(context) + 52;
