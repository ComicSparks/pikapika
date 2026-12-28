import 'package:flutter/material.dart';
import 'package:pikapika/basic/Cross.dart';
import 'package:pikapika/basic/config/RecommendLinks.dart';

import 'MeStyle.dart';

class RecommendLinksPanel extends StatefulWidget {
  final EdgeInsetsGeometry padding;

  const RecommendLinksPanel({
    Key? key,
    this.padding = const EdgeInsets.fromLTRB(0, 0, 0, 0),
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _RecommendLinksPanelState();
}

class _RecommendLinksPanelState extends State<RecommendLinksPanel> {
  @override
  void initState() {
    recommendLinksEvent.subscribe(_setState);
    super.initState();
  }

  @override
  void dispose() {
    recommendLinksEvent.unsubscribe(_setState);
    super.dispose();
  }

  void _setState(_) {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final links = currentRecommendLinks();
    if (links.isEmpty) {
      return const SizedBox.shrink();
    }
    final accent = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MeGroupLabel('推荐'),
        MeCardGroup(
          children: [
            for (final entry in links.entries)
              MeRow(
                icon: Icons.send_outlined,
                color: accent,
                label: entry.key,
                onTap: () => openUrl(entry.value),
              ),
          ],
        ),
      ],
    );
  }
}
