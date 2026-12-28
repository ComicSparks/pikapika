import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/basic/config/IsPro.dart';
import 'package:pikapika/basic/enum/Sort.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import '../basic/Entities.dart';
import 'components/ComicPager.dart';
import 'components/Common.dart';
import 'components/DownloadComicsScreen.dart';
import 'components/GoDownloadSelect.dart';
import 'components/RightClickPop.dart';

// 收藏的漫画
class FavouritePaperScreen extends StatefulWidget {
  final bool embedded;

  const FavouritePaperScreen({this.embedded = false, Key? key})
    : super(key: key);

  @override
  State<StatefulWidget> createState() => FavouritePaperScreenState();
}

class FavouritePaperScreenState extends State<FavouritePaperScreen> {
  late final _comicListController = ComicListController();
  final _pagerController = ComicPagerController();
  String _sort = SORT_TIME_NEWEST;

  Future<void> reload() => _pagerController.reload(resetPage: true);

  Future<ComicsPage> _fetch(String _currentSort, int _currentPage) {
    return method.favouriteComics(
      widget.embedded ? _sort : _currentSort,
      _currentPage,
    );
  }

  void toggleSelect() {
    if (!_comicListController.selecting && !isPro) {
      defaultToast(context, tr("app.pro_required"));
      return;
    }
    setState(() {
      _comicListController.selecting = !_comicListController.selecting;
    });
  }

  Future<void> chooseSort() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: Text(tr('screen.favourite_paper.sort')),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, SORT_TIME_NEWEST),
              child: const Text(LABEL_TIME_NEWEST),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, SORT_TIME_OLDEST),
              child: const Text(LABEL_TIME_OLDEST),
            ),
          ],
        );
      },
    );
    if (chosen == null || chosen == _sort) return;
    setState(() {
      _sort = chosen;
    });
  }

  @override
  Widget build(BuildContext context) {
    return rightClickPop(
      child: buildScreen(context),
      context: context,
      canPop: !widget.embedded,
    );
  }

  Widget _pager({List<Widget>? trailing}) {
    return ComicPager(
      key: Key("FAV:$_sort"),
      fetchPage: _fetch,
      coll: true,
      comicListController: _comicListController,
      pagerController: _pagerController,
      hideSort: widget.embedded,
      sort: widget.embedded ? _sort : null,
      trailing: trailing,
      pagerBorder: false,
    );
  }

  Widget _selectBar() {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          const Spacer(),
          TextButton(
            onPressed: () {
              setState(() {
                _comicListController.selecting = false;
              });
            },
            child: Text(tr('app.cancel')),
          ),
          TextButton(
            onPressed: () => _comicListController.selectAll(),
            child: Text(tr('app.select_all')),
          ),
          TextButton(
            onPressed: () async {
              var list = _comicListController.selected;
              if (list.isEmpty) {
                defaultToast(context, tr("app.please_select_comic"));
                return;
              }
              list = list.toList();
              setState(() {
                _comicListController.selecting = false;
              });
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (BuildContext context) {
                    return DownloadComicsScreen(list);
                  },
                ),
              );
            },
            child: Text(tr('app.confirm')),
          ),
        ],
      ),
    );
  }

  Widget buildScreen(BuildContext context) {
    if (widget.embedded) {
      return WillPopScope(
        onWillPop: () async {
          if (_comicListController.selecting) {
            setState(() {
              _comicListController.selecting = false;
            });
            return false;
          }
          return true;
        },
        child: Column(
          children: [
            if (_comicListController.selecting) _selectBar(),
            Expanded(
              child: _pager(
                trailing: _comicListController.selecting
                    ? null
                    : [
                        IconButton(
                          tooltip: tr('components.common.batch_download'),
                          onPressed: toggleSelect,
                          icon: Icon(
                            Icons.library_add_check_outlined,
                            color: isPro ? null : Colors.grey,
                          ),
                        ),
                        IconButton(
                          tooltip: tr('screen.favourite_paper.sort'),
                          onPressed: chooseSort,
                          icon: const Icon(Icons.sort),
                        ),
                      ],
              ),
            ),
          ],
        ),
      );
    }
    PreferredSizeWidget appBar = AppBar(
      title: Text(tr('screen.favourite_paper.favourite')),
      actions: [batchDownloadAction(_comicListController, setState)],
    );
    if (_comicListController.selecting) {
      appBar = downAppBar(context, _comicListController, setState);
    }
    return WillPopScope(
      onWillPop: () async {
        if (_comicListController.selecting) {
          setState(() {
            _comicListController.selecting = false;
          });
          return false;
        }
        return true;
      },
      child: Scaffold(appBar: appBar, body: _pager()),
    );
  }
}
