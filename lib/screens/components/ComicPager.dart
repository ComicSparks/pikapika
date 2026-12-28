import 'package:pikapika/i18.dart';
import 'package:event/event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/config/ListLayout.dart';
import 'package:pikapika/basic/config/PagerAction.dart';
import 'package:pikapika/basic/config/ShadowCategoriesEvent.dart';
import 'package:pikapika/basic/enum/Sort.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import 'package:pikapika/screens/components/ContentError.dart';
import 'package:pikapika/screens/components/PagerCapsule.dart';
import '../../basic/Common.dart';
import '../../basic/config/IsPro.dart';
import 'ContentLoading.dart';

class ComicPagerController {
  Future<void> Function({bool resetPage})? _handler;

  Future<void> reload({bool resetPage = true}) async {
    final handler = _handler;
    if (handler != null) {
      await handler(resetPage: resetPage);
    }
  }

  void _attach(Future<void> Function({bool resetPage}) handler) {
    _handler = handler;
  }

  void _detach(Future<void> Function({bool resetPage}) handler) {
    if (_handler == handler) {
      _handler = null;
    }
  }
}

// 漫画列页
class ComicPager extends StatefulWidget {
  final bool coll;
  final ComicListController? comicListController;
  final ComicPagerController? pagerController;
  final Future<ComicsPage> Function(String sort, int page) fetchPage;
  final bool hideSort;
  final String? sort;
  final List<Widget>? trailing;
  final bool pagerBorder;

  const ComicPager({
    required this.fetchPage,
    this.coll = false,
    Key? key,
    // required
    this.comicListController,
    this.pagerController,
    this.hideSort = false,
    this.sort,
    this.trailing,
    this.pagerBorder = true,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _ComicPagerState();
}

class _ComicPagerState extends State<ComicPager> {
  @override
  void initState() {
    shadowCategoriesEvent.subscribe(_onShadowChange);
    pagerActionEvent.subscribe(_onShadowChange);
    listLayoutEvent.subscribe(_onShadowChange);
    super.initState();
  }

  @override
  void dispose() {
    shadowCategoriesEvent.unsubscribe(_onShadowChange);
    pagerActionEvent.unsubscribe(_onShadowChange);
    listLayoutEvent.unsubscribe(_onShadowChange);
    super.dispose();
  }

  void _onShadowChange(EventArgs? args) {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    switch (currentPagerAction()) {
      case PagerAction.CONTROLLER:
        return ControllerComicPager(
          fetchPage: widget.fetchPage,
          comicListController: widget.comicListController,
          pagerController: widget.pagerController,
          coll: widget.coll,
          hideSort: widget.hideSort,
          sort: widget.sort,
          trailing: widget.trailing,
          pagerBorder: widget.pagerBorder,
        );
      case PagerAction.STREAM:
        return StreamComicPager(
          fetchPage: widget.fetchPage,
          comicListController: widget.comicListController,
          pagerController: widget.pagerController,
          coll: widget.coll,
          hideSort: widget.hideSort,
          sort: widget.sort,
          trailing: widget.trailing,
        );
      default:
        return Container();
    }
  }
}

class ControllerComicPager extends StatefulWidget {
  final bool coll;
  final ComicListController? comicListController;
  final ComicPagerController? pagerController;
  final Future<ComicsPage> Function(String sort, int page) fetchPage;
  final bool hideSort;
  final String? sort;
  final List<Widget>? trailing;
  final bool pagerBorder;

  const ControllerComicPager({
    Key? key,
    required this.fetchPage,
    required this.comicListController,
    this.pagerController,
    required this.coll,
    this.hideSort = false,
    this.sort,
    this.trailing,
    this.pagerBorder = true,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _ControllerComicPagerState();
}

class _ControllerComicPagerState extends State<ControllerComicPager> {
  final TextEditingController _textEditController = TextEditingController(
    text: '',
  );
  late String _currentSort = widget.sort ?? SORT_TIME_NEWEST;
  late int _currentPage = 1;
  ComicsPage? _comicsPage;
  Object? _error;
  StackTrace? _stackTrace;
  bool _loading = false;

  Future<void> _reloadFromController({bool resetPage = true}) {
    return _load(resetPage: resetPage);
  }

  Future<void> _load({bool resetPage = false}) async {
    if (resetPage) {
      _currentPage = 1;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.fetchPage(_currentSort, _currentPage);
      if (!mounted) return;
      setState(() {
        _comicsPage = page;
        _loading = false;
      });
    } catch (e, s) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    widget.pagerController?._attach(_reloadFromController);
    _load();
    super.initState();
  }

  @override
  void dispose() {
    widget.pagerController?._detach(_reloadFromController);
    _textEditController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_comicsPage == null && _loading) {
      return ContentLoading(label: tr('app.loading'));
    }
    if (_comicsPage == null && _error != null) {
      return ContentError(
        error: _error,
        stackTrace: _stackTrace,
        onRefresh: _load,
      );
    }
    final comicsPage = _comicsPage;
    if (comicsPage == null) {
      return ContentLoading(label: tr('app.loading'));
    }
    return Column(
      children: [
        if (!widget.hideSort)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: DropdownButton(
                items: widget.coll ? collItems : items,
                value: _currentSort,
                onChanged: (String? value) {
                  if (value != null) {
                    _currentPage = 1;
                    _currentSort = value;
                    _load();
                  }
                },
              ),
            ),
          ),
        _pagerBar(comicsPage),
        Expanded(
          child: ComicList(
            comicsPage.docs,
            appendWidget: NextPageCapsule(
              text: '下一页',
              enabled: comicsPage.page < comicsPage.pages,
              onTap: () => _goNextPage(comicsPage),
            ),
            listController: widget.comicListController,
            onRefresh: () => _load(resetPage: true),
          ),
        ),
      ],
    );
  }

  Widget _pagerBar(ComicsPage comicsPage) {
    final pager = PagerCapsule(
      page: comicsPage.page,
      pages: comicsPage.pages,
      quiet: true,
      showBorder: widget.pagerBorder,
      margin: widget.trailing == null
          ? const EdgeInsets.fromLTRB(14, 8, 14, 8)
          : const EdgeInsets.fromLTRB(10, 2, 4, 2),
      onPrev: () {
        if (comicsPage.page > 1) {
          _currentPage = comicsPage.page - 1;
          _load();
        }
      },
      onNext: () => _goNextPage(comicsPage),
      onJump: () => _jumpPage(comicsPage),
    );
    if (widget.trailing == null) {
      return pager;
    }
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(child: pager),
          ...widget.trailing!,
        ],
      ),
    );
  }

  void _goNextPage(ComicsPage comicsPage) {
    if (comicsPage.page < comicsPage.pages) {
      if (_currentPage >= 10 && !isPro) {
        defaultToast(context, "发电以后才能看10页以后的内容");
        return;
      }
      _currentPage = comicsPage.page + 1;
      _load();
    }
  }

  void _jumpPage(ComicsPage comicsPage) {
    _textEditController.clear();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: Card(
            child: TextField(
              controller: _textEditController,
              decoration: const InputDecoration(labelText: "请输入页数："),
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'\d+')),
              ],
            ),
          ),
          actions: <Widget>[
            MaterialButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('取消'),
            ),
            MaterialButton(
              onPressed: () {
                Navigator.pop(context);
                var text = _textEditController.text;
                if (text.isEmpty || text.length > 5) {
                  return;
                }
                var num = int.parse(text);
                if (num == 0 || num > comicsPage.pages) {
                  return;
                }
                if (num > 10 && !isPro) {
                  defaultToast(context, "发电以后才能看10页以后的内容");
                  return;
                }
                _currentPage = num;
                _load();
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }
}

class StreamComicPager extends StatefulWidget {
  final bool coll;
  final ComicListController? comicListController;
  final ComicPagerController? pagerController;
  final Future<ComicsPage> Function(String sort, int page) fetchPage;
  final bool hideSort;
  final String? sort;
  final List<Widget>? trailing;

  const StreamComicPager({
    Key? key,
    required this.fetchPage,
    required this.comicListController,
    this.pagerController,
    required this.coll,
    this.hideSort = false,
    this.sort,
    this.trailing,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _StreamComicPagerState();
}

class _StreamComicPagerState extends State<StreamComicPager> {
  final TextEditingController _textEditController = TextEditingController(
    text: '',
  );
  var _scrollController = ScrollController();
  late String _currentSort =
      widget.sort ?? (widget.coll ? SORT_TIME_NEWEST : SORT_DEFAULT);
  late int _currentPage = 1;
  late int _maxPage = 0;
  late List<ComicSimple> _list = [];
  late bool _loading = false;
  late bool _over = false;
  late bool _error = false;
  late bool _noPro = false;

  // late Future<dynamic> _pageFuture;

  _onSetOffset(int i) {
    _list.clear();
    _currentPage = i;
    _load();
  }

  void _onScroll() {
    if (_over ||
        _error ||
        _loading ||
        _noPro ||
        !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (!position.hasPixels || !position.hasContentDimensions) {
      return;
    }
    if (position.pixels + MediaQuery.of(context).size.height / 2 <
        position.maxScrollExtent) {
      return;
    }
    _load();
  }

  void _replaceScrollController(EventArgs? args) {
    final previous = _scrollController;
    previous.removeListener(_onScroll);
    _scrollController = ScrollController()..addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous.dispose();
    });
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _reloadFromController({bool resetPage = true}) {
    return _refresh(resetPage: resetPage);
  }

  Future<void> _refresh({bool resetPage = true}) async {
    if (resetPage) {
      _list = [];
      _currentPage = 1;
      _over = false;
      _error = false;
      _noPro = false;
    }
    await _fetch();
  }

  Future<dynamic> _load() async {
    setState(() {
      //_pageFuture =
      _fetch();
    });
  }

  Future<dynamic> _fetch() async {
    _error = false;
    setState(() {
      _loading = true;
    });
    try {
      var page = await widget.fetchPage(_currentSort, _currentPage);
      // setState(() {
      _currentPage++;
      _maxPage = page.pages;
      _list.addAll(page.docs);
      _over = page.page >= page.pages;
      _noPro = _currentPage > 10 && !isPro;
      // });
      widget.comicListController?.loadViewed();
    } catch (e, s) {
      _error = true;
      print("$e\n$s");
      rethrow;
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    widget.pagerController?._attach(_reloadFromController);
    _load();
    _scrollController.addListener(_onScroll);
    listLayoutEvent.subscribe(_replaceScrollController);
    super.initState();
  }

  @override
  void dispose() {
    widget.pagerController?._detach(_reloadFromController);
    listLayoutEvent.unsubscribe(_replaceScrollController);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _textEditController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildPagerBar(context),
        Expanded(
          child: ComicList(
            _list,
            scrollController: _scrollController,
            appendWidget: _buildLoadingCell(),
            listController: widget.comicListController,
            onRefresh: _refresh,
          ),
        ),
      ],
    );
  }

  Widget _streamPagerLabel() {
    return InkWell(
      onTap: _jumpPage,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text("已经加载 ${_currentPage - 1} / $_maxPage 页"),
      ),
    );
  }

  Widget _buildPagerBar(BuildContext context) {
    final trailing = widget.trailing;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          if (!widget.hideSort)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: DropdownButton(
                items: widget.coll ? collItems : items,
                value: _currentSort,
                onChanged: (String? value) {
                  if (value != null) {
                    _list = [];
                    _currentPage = 1;
                    _currentSort = value;
                    _load();
                  }
                },
              ),
            ),
          Expanded(
            child: Align(
              alignment: trailing == null
                  ? Alignment.center
                  : Alignment.centerLeft,
              child: _streamPagerLabel(),
            ),
          ),
          if (trailing != null) ...trailing,
        ],
      ),
    );
  }

  void _jumpPage() {
    _textEditController.clear();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: Card(
            child: TextField(
              controller: _textEditController,
              decoration: const InputDecoration(labelText: "请输入页数："),
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'\d+')),
              ],
            ),
          ),
          actions: <Widget>[
            MaterialButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('取消'),
            ),
            MaterialButton(
              onPressed: () {
                Navigator.pop(context);
                var text = _textEditController.text;
                if (text.isEmpty || text.length > 5) {
                  return;
                }
                var num = int.parse(text);
                if (num == 0 || num > _maxPage) {
                  return;
                }
                if (_currentPage >= 10 && !isPro) {
                  defaultToast(context, "发电以后才能看10页以后的内容");
                  return;
                }
                _currentPage = num;
                _onSetOffset(num);
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }

  Widget? _buildLoadingCell() {
    if (_noPro) {
      return const NextPageCapsule(text: '发电以后才能看10页以后的内容');
    }
    if (_error) {
      return NextPageCapsule(
        text: '网络错误 / 点击刷新',
        onTap: () {
          setState(() {
            _error = false;
          });
          _load();
        },
      );
    }
    if (_loading) {
      return const NextPageCapsule(text: '加载中', busy: true);
    }
    return null;
  }
}
