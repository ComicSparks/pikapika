import 'package:pikapika/i18.dart';
import 'package:event/event.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/config/ShadowCategoriesEvent.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import 'package:pikapika/screens/components/FitButton.dart';
import 'ContentBuilder.dart';
import 'ContentMessage.dart';

class ComicListBuilder extends StatefulWidget {
  final Future<List<ComicSimple>> Function() takeList;

  const ComicListBuilder(this.takeList, {Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _ComicListBuilderState();
}

class _ComicListBuilderState extends State<ComicListBuilder> {
  late Future<List<ComicSimple>> _future = widget.takeList();
  late Key _key = UniqueKey();

  @override
  void initState() {
    shadowCategoriesEvent.subscribe(_onShadowChange);
    super.initState();
  }

  @override
  void dispose() {
    shadowCategoriesEvent.unsubscribe(_onShadowChange);
    super.dispose();
  }

  void _onShadowChange(EventArgs? args) {
    setState(() {});
  }

  Future<void> _reload() async {
    final future = widget.takeList();
    setState(() {
      _future = future;
    });
    await future;
  }

  @override
  Widget build(BuildContext context) {
    return ContentBuilder(
      key: _key,
      future: _future,
      onRefresh: _reload,
      successBuilder:
          (BuildContext context, AsyncSnapshot<List<ComicSimple>> snapshot) {
        final data = snapshot.data ?? const <ComicSimple>[];
        if (data.isEmpty) {
          return ContentMessage(
            message: tr('screen.comic_collections.no_resource'),
            icon: Icons.no_sim_outlined,
            onRefresh: _reload,
          );
        }
        return ComicList(
          data,
          onRefresh: _reload,
          appendWidget: FitButton(
            onPressed: _reload,
            text: tr('app.refresh'),
          ),
        );
      },
    );
  }
}
