import 'package:flutter/material.dart';
import 'package:pikapika/i18.dart';
import 'package:pikapika/basic/Method.dart';

import 'components/ComicListBuilder.dart';
import 'components/RightClickPop.dart';

// 随机漫画页面
class RandomComicsScreen extends StatefulWidget {
  final bool embedded;

  const RandomComicsScreen({this.embedded = false, Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _RandomComicsScreenState();
}

class _RandomComicsScreenState extends State<RandomComicsScreen> {

  @override
  Widget build(BuildContext context){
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
          : AppBar(
              title: Text(tr('screen.random_comics.title')),
            ),
      body: ComicListBuilder(method.randomComics),
    );
  }
}
