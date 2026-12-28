import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import 'package:pikapika/screens/components/ContentBuilder.dart';
import 'package:pikapika/screens/components/ContentMessage.dart';

import 'components/RightClickPop.dart';
import 'components/TextTabs.dart';

class ComicCollectionsScreen extends StatefulWidget {
  final bool embedded;

  const ComicCollectionsScreen({this.embedded = false, Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _ComicCollectionsScreenState();
}

class _ComicCollectionsScreenState extends State<ComicCollectionsScreen> {
  late Future<List<Collection>> _future;
  late Key _key = UniqueKey();

  @override
  void initState() {
    _future = method.collections();
    super.initState();
  }

  Future<void> _reload() async {
    final future = method.collections();
    setState(() {
      _future = future;
    });
    await future;
  }

  @override
  void dispose() {
    // TODO: implement dispose
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return rightClickPop(
      child: buildScreen(context),
      context: context,
      canPop: !widget.embedded,
    );
  }

  Widget buildScreen(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: Text(tr('categories.recommend'))),
      body: ContentBuilder(
        key: _key,
        future: _future,
        onRefresh: _reload,
        successBuilder: (
          BuildContext context,
          AsyncSnapshot<List<Collection>> snapshot,
        ) {
          final collection = snapshot.requireData;
          if (collection.isEmpty) {
            return ContentMessage(
              message: tr('screen.comic_collections.no_resource'),
              icon: Icons.no_sim_outlined,
              onRefresh: _reload,
            );
          }
          final AppBarThemeData appBarTheme = AppBarTheme.of(context);
          final Color titleColor = widget.embedded
              ? Theme.of(context).colorScheme.onSurface
              : (appBarTheme.foregroundColor ?? Colors.white);
          return DefaultTabController(
            length: collection.length,
            child: Scaffold(
              appBar: PreferredSizeContainer(
                color: widget.embedded
                    ? Theme.of(context).scaffoldBackgroundColor
                    : appBarTheme.backgroundColor,
                child: PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: Builder(
                    builder: (context) {
                      final controller = DefaultTabController.of(context);
                      final labels = collection
                          .map((e) => e.title.indexOf("推薦") > 0
                              ? e.title.substring(0, e.title.indexOf("推薦"))
                              : e.title)
                          .toList();
                      return AnimatedBuilder(
                        animation: controller,
                        builder: (context, _) => TextTabs(
                          labels: labels,
                          index: controller.index,
                          onChanged: controller.animateTo,
                          scrollable: true,
                          selectedColor: titleColor,
                          unselectedColor: titleColor.withValues(alpha: 0.7),
                          indicatorColor: titleColor.withValues(alpha: 0.85),
                        ),
                      );
                    },
                  ),
                ),
              ),
              body: TabBarView(
                children: collection
                    .map((e) => ComicList(e.comics, onRefresh: _reload))
                    .toList(),
              ),
            ),
          );
        },
      ),
    );
  }
}

class PreferredSizeContainer extends StatelessWidget
    implements PreferredSizeWidget {
  final PreferredSizeWidget child;
  final Color? color;

  const PreferredSizeContainer({
    required this.child,
    this.color,
    Key? key,
  }) : super(key: key);

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color,
      child: child,
    );
  }
}
