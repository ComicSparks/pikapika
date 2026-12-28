import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/screens/ComicsScreen.dart';
import 'package:pikapika/basic/Navigator.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/config/ContentConvert.dart';
import 'package:pikapika/basic/config/TagFavorite.dart';
import 'TextTabs.dart';

// 漫画tag
class ComicTagsCard extends StatefulWidget {
  final List<String> tags;

  const ComicTagsCard(this.tags, {Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _ComicTagsCardState();
}

class _ComicTagsCardState extends State<ComicTagsCard> {
  Future<void> _onLongPress(String tag) async {
    final bool favorite = isTagFavorite(tag);
    final String action = favorite
        ? tr('tag_favorite.remove_favorite')
        : tr('tag_favorite.add_favorite');
    final String? choose = await chooseListDialog(context, tag, [action]);
    if (choose == action) {
      if (favorite) {
        await removeTagFavorite(tag);
      } else {
        await addTagFavorite(tag);
      }
      if (mounted) {
        defaultToast(
          context,
          favorite
              ? tr('tag_favorite.removed')
              : tr('tag_favorite.added'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tags = widget.tags;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: softDividerColor(context),
            width: 0.6,
          ),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: tags.map((e) {
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              navPushOrReplace(context, (context) => ComicsScreen(tag: e));
            },
            onLongPress:
                tagFavoriteEnable ? () => _onLongPress(e) : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: CcText(
                e,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
