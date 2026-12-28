import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/entity_convert.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import 'package:pikapika/screens/components/CommonData.dart';

class ComicSubscribesScreen extends StatefulWidget {
  final bool embedded;

  const ComicSubscribesScreen({this.embedded = false, Key? key}) : super(key: key);

  @override
  State<ComicSubscribesScreen> createState() => ComicSubscribesScreenState();
}

class ComicSubscribesScreenState extends State<ComicSubscribesScreen> {
  @override
  void initState() {
    super.initState();
    subscribedEvent.subscribe(_setState);
    updateSubscribed();
  }

  Future<void> reload() => updateSubscribed();

  @override
  void dispose() {
    subscribedEvent.unsubscribe(_setState);
    super.dispose();
  }

  _setState(_) {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                const Spacer(),
                _popMenu(context),
              ],
            ),
          ),
          Expanded(child: _body(context)),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('screen.comic_subscribes.update_reminder')),
        actions: [
          _popMenu(context),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final subs = allSubscribed.values.toList();
    List<ComicSimple> comicList = [];
    for (var comicSubscribe in subs) {
      comicList.add(comicSimpleFromSubscribe(comicSubscribe));
    }
    return ComicList(
      comicList,
      onRefresh: () async {
        await updateSubscribed();
      },
    );
  }
}

Widget _popMenu(BuildContext context) {
  return PopupMenuButton<int>(
    icon: const Icon(Icons.more_vert),
    itemBuilder: (BuildContext context) => <PopupMenuItem<int>>[
      PopupMenuItem<int>(
        value: 0,
        child: ListTile(
          leading: const Icon(Icons.share),
          title: Text(tr('screen.comic_subscribes.check_update')),
        ),
      ),
      PopupMenuItem<int>(
        value: 1,
        child: ListTile(
          leading: const Icon(Icons.image_search),
          title: Text(tr('screen.comic_subscribes.cancel_all_update_reminder')),
        ),
      ),
    ],
    onSelected: (int value) {
      switch (value) {
        case 0:
          updateSubscribedForce();
          break;
        case 1:
          removeAllSubscribed();
          break;
      }
    },
  );
}

int comicSubscribeNewCount() {
  if (allSubscribed.values.isEmpty) return 0;
  return allSubscribed.values
      .map((e) => e.newEpCount)
      .reduce((value, element) => value + element);
}
