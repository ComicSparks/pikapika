import 'package:flutter/material.dart';

const _pagerTextStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w400);

class PagerCapsule extends StatelessWidget {
  final int page;
  final int pages;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onJump;
  final EdgeInsetsGeometry margin;

  const PagerCapsule({
    super.key,
    required this.page,
    required this.pages,
    this.onPrev,
    this.onNext,
    this.onJump,
    this.margin = const EdgeInsets.fromLTRB(14, 4, 14, 4),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyMedium?.color;
    final mute = (textColor ?? Colors.grey).withValues(alpha: .35);
    Widget side(String text, bool enabled, VoidCallback? onTap) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Center(
            child: Text(
              text,
              style: _pagerTextStyle.copyWith(
                color: enabled ? textColor : mute,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 32,
      margin: margin,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          side('‹ 上一页', page > 1, onPrev),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onJump,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 64),
              child: Center(
                child: Text(
                  '$page / $pages',
                  style: _pagerTextStyle.copyWith(color: textColor),
                ),
              ),
            ),
          ),
          side('下一页 ›', page < pages, onNext),
        ],
      ),
    );
  }
}

class StreamPagerCapsule extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  const StreamPagerCapsule({
    super.key,
    required this.text,
    this.onTap,
    this.margin = const EdgeInsets.fromLTRB(14, 4, 14, 4),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyMedium?.color;
    return Container(
      height: 32,
      margin: margin,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: Text(text, style: _pagerTextStyle.copyWith(color: textColor)),
        ),
      ),
    );
  }
}

class NextPageCapsule extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool busy;
  final bool enabled;

  const NextPageCapsule({
    super.key,
    required this.text,
    this.onTap,
    this.busy = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = enabled && !busy;
    final mute = (theme.textTheme.bodyMedium?.color ?? Colors.grey).withOpacity(
      .35,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Material(
        color: Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(color: theme.dividerColor.withValues(alpha: .22)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: active ? onTap : null,
          child: SizedBox(
            height: 42,
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.primary,
                      ),
                    )
                  : Text(
                      text,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: active ? theme.textTheme.bodySmall?.color : mute,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
