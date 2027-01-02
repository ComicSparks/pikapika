import 'package:event/event.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/basic/config/CategoriesHidden.dart';
import 'package:pikapika/basic/config/CategoriesSort.dart';
import 'package:pikapika/basic/config/ContentConvert.dart';
import 'package:pikapika/basic/config/IconLoading.dart';
import 'package:pikapika/basic/config/IsPro.dart';
import 'package:pikapika/basic/config/PagerAction.dart';
import 'package:pikapika/basic/config/ShadowCategories.dart';
import 'package:pikapika/basic/config/ShadowCategoriesEvent.dart';
import 'package:pikapika/basic/config/ShadowCategoriesMode.dart';
import 'package:pikapika/basic/enum/Sort.dart';
import 'package:pikapika/basic/store/Categories.dart';
import 'package:pikapika/i18.dart';
import 'package:pikapika/screens/ComicCollectionsScreen.dart';
import 'package:pikapika/screens/RankingsScreen.dart';
import 'package:pikapika/screens/SearchScreen.dart';
import 'package:pikapika/screens/components/ComicList.dart';
import 'package:pikapika/screens/components/ComicPager.dart';
import 'package:pikapika/screens/components/ContentError.dart';
import 'package:pikapika/screens/components/ContentLoading.dart';
import 'GamesScreen.dart';
import 'RandomComicsScreen.dart';
import 'SearchAuthorScreen.dart';
import 'components/DownloadComicsScreen.dart';

// 浏览
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  int _tab = 0;
  final _loaded = <int>{0};
  String? _category;
  late String _sort = currentPagerAction() == PagerAction.STREAM
      ? SORT_DEFAULT
      : SORT_TIME_NEWEST;
  bool _searchAuthor = false;
  final _searchController = TextEditingController();
  final _comicListController = ComicListController();
  late Future<List<Category>> _categoriesFuture = _fetch();

  Future<List<Category>> _fetch() async {
    List<Category> categories = await method.categories();
    storedCategories = [];
    for (var element in categories) {
      if (!element.isWeb) {
        storedCategories.add(element.title);
      }
    }
    return categories;
  }

  void _reloadCategories() {
    setState(() {
      _categoriesFuture = _fetch();
    });
  }

  @override
  void initState() {
    shadowCategoriesEvent.subscribe(_onShadowChange);
    categoriesSortEvent.subscribe(_onShadowChange);
    categoriesHiddenEvent.subscribe(_onShadowChange);
    pagerActionEvent.subscribe(_onPagerActionChange);
    super.initState();
  }

  @override
  void dispose() {
    shadowCategoriesEvent.unsubscribe(_onShadowChange);
    categoriesSortEvent.unsubscribe(_onShadowChange);
    categoriesHiddenEvent.unsubscribe(_onShadowChange);
    pagerActionEvent.unsubscribe(_onPagerActionChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onPagerActionChange(EventArgs? args) {
    setState(() {});
  }

  void _onShadowChange(EventArgs? args) {
    _reloadCategories();
  }

  List<String> _visibleCategories(List<Category> categories) {
    final hidden = getCategoriesHidden();
    final names = <String>[];
    for (final c in categories) {
      if (c.isWeb) continue;
      switch (currentShadowCategoriesMode()) {
        case ShadowCategoriesMode.BLACK_LIST:
          if (shadowCategories.contains(c.title)) continue;
          break;
        case ShadowCategoriesMode.WHITE_LIST:
          if (!shadowCategories.contains(c.title)) continue;
          break;
      }
      if (hidden.contains(c.title)) continue;
      names.add(c.title);
    }
    final sort = getCategoriesSort();
    names.sort((a, b) {
      var aIndex = sort.indexOf(a);
      var bIndex = sort.indexOf(b);
      if (aIndex == bIndex) {
        aIndex = names.indexOf(a);
        bIndex = names.indexOf(b);
      }
      if (aIndex == -1) return 1;
      if (bIndex == -1) return -1;
      return aIndex - bIndex;
    });
    return names;
  }

  Future<ComicsPage> _load(String sort, int page) {
    if (currentPagerAction() == PagerAction.CONTROLLER &&
        _comicListController.selecting) {
      setState(() {
        _comicListController.selecting = false;
      });
    }
    return method.comics(sort, page, category: _category ?? '');
  }

  void _submitSearch(String value) {
    final keyword = value.trim();
    if (keyword.isEmpty) return;
    Navigator.push(
      context,
      mixRoute(
        builder: (context) => _searchAuthor
            ? SearchAuthorScreen(author: keyword, category: _category)
            : SearchScreen(keyword: keyword, category: _category),
      ),
    );
  }

  void _toggleBatchDownload() {
    if (!_comicListController.selecting && !isPro) {
      defaultToast(context, tr('app.pro_required'));
      return;
    }
    setState(() {
      _comicListController.selecting = !_comicListController.selecting;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          _BrowseTabs(
            index: _tab,
            onChanged: (i) => setState(() {
              _tab = i;
              _loaded.add(i);
            }),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _buildCategoryTab(),
                _loaded.contains(1)
                    ? const RankingsScreen(embedded: true)
                    : const SizedBox.shrink(),
                _loaded.contains(2)
                    ? const RandomComicsScreen(embedded: true)
                    : const SizedBox.shrink(),
                _loaded.contains(3)
                    ? const ComicCollectionsScreen(embedded: true)
                    : const SizedBox.shrink(),
                _loaded.contains(4)
                    ? const GamesScreen(embedded: true)
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTab() {
    return FutureBuilder<List<Category>>(
      future: _categoriesFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ContentError(
            error: snapshot.error,
            stackTrace: snapshot.stackTrace,
            onRefresh: () async => _reloadCategories(),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return ContentLoading(label: tr('app.loading'));
        }
        final categories = _visibleCategories(snapshot.data ?? const []);
        if (_category != null && !categories.contains(_category)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _category = null);
          });
        }
        return Column(
          children: [
            if (_comicListController.selecting)
              _selectBar()
            else
              _filterRow(categories),
            Expanded(
              child: ComicPager(
                key: ValueKey('browse:${_category ?? ''}:$_sort'),
                fetchPage: _load,
                comicListController: _comicListController,
                hideSort: true,
                sort: _sort,
              ),
            ),
          ],
        );
      },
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
                defaultToast(context, tr('app.please_select_comic'));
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

  static const _filterFontSize = 14.0;
  static const _filterTextStyle = TextStyle(
    fontSize: _filterFontSize,
    fontWeight: FontWeight.w400,
  );

  Widget _filterRow(List<String> categories) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 380;
        final filters = _filterControls(categories, expandCategory: stacked);
        if (!stacked) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
            child: Row(
              children: [
                ...filters,
                const SizedBox(width: 6),
                Expanded(child: _searchField()),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
          child: Column(
            children: [
              Row(children: filters),
              const SizedBox(height: 4),
              _searchField(),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _filterControls(
    List<String> categories, {
    required bool expandCategory,
  }) {
    final minCategoryWidth = 20 + 4 + _hanWidth(context, 3);
    final category = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minCategoryWidth,
        maxWidth: expandCategory ? double.infinity : 132,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isDense: true,
          isExpanded: true,
          icon: const SizedBox.shrink(),
          iconSize: 0,
          style: _filterTextStyle.copyWith(
            color: Theme.of(context).textTheme.bodyMedium?.color,
          ),
          value: _category ?? '',
          items: [
            DropdownMenuItem(
              value: '',
              child: _categoryLabel(tr('categories.all')),
            ),
            for (final name in categories)
              DropdownMenuItem(
                value: name,
                child: _categoryLabel(ccConvert(name)),
              ),
          ],
          onChanged: (value) {
            setState(() {
              _category = (value == null || value.isEmpty) ? null : value;
            });
          },
        ),
      ),
    );
    return [
      if (expandCategory) Expanded(child: category) else category,
      const SizedBox(width: 6),
      DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isDense: true,
          style: _filterTextStyle.copyWith(
            color: Theme.of(context).textTheme.bodyMedium?.color,
          ),
          value: _sort,
          items: [
            for (final item in _shortSortItems)
              DropdownMenuItem(
                value: item.$1,
                child: Text(item.$2, style: _filterTextStyle),
              ),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() => _sort = value);
          },
        ),
      ),
      IconButton(
        tooltip: tr('components.common.batch_download'),
        onPressed: _toggleBatchDownload,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        icon: Icon(
          Icons.library_add_check_outlined,
          size: 20,
          color: isPro ? null : Colors.grey,
        ),
      ),
    ];
  }

  Widget _searchField() {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 32,
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onSubmitted: _submitSearch,
        style: _filterTextStyle,
        decoration: InputDecoration(
          isDense: true,
          hintText: _searchAuthor
              ? tr('screen.search_author.search_hint')
              : tr('screen.categories.search_hint'),
          hintStyle: _filterTextStyle.copyWith(
            color: Theme.of(context).hintColor,
          ),
          prefixIcon: IconButton(
            tooltip: _searchAuthor
                ? tr('screen.search_author.title')
                : tr('screen.categories.search_hint'),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            icon: Icon(
              _searchAuthor ? Icons.person_search : Icons.search,
              size: 18,
            ),
            onPressed: () => setState(() => _searchAuthor = !_searchAuthor),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 32,
            minHeight: 32,
          ),
          filled: true,
          fillColor: scheme.primary.withValues(alpha: 0.08),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
              color: scheme.outline.withValues(alpha: 0.35),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
              color: scheme.outline.withValues(alpha: 0.35),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: scheme.primary),
          ),
        ),
      ),
    );
  }

  List<(String, String)> get _shortSortItems => [
    (SORT_DEFAULT, tr('screen.categories.sort_default')),
    (SORT_TIME_NEWEST, tr('screen.categories.sort_time_newest')),
    (SORT_TIME_OLDEST, tr('screen.categories.sort_time_oldest')),
    (SORT_LIKE_MOST, tr('screen.categories.sort_like')),
    (SORT_GIVE_MOST, tr('screen.categories.sort_view')),
  ];

  Widget _categoryLabel(String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.filter_alt_outlined, size: 16),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: _hanWidth(context, 3)),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _filterTextStyle,
          ),
        ),
      ],
    );
  }

  double _hanWidth(BuildContext context, int count) {
    final painter = TextPainter(
      text: TextSpan(
        text: '汉' * count,
        style: const TextStyle(fontSize: _filterFontSize),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.width;
  }
}

class _BrowseTabs extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const _BrowseTabs({required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final labels = [
      tr('app.categories'),
      tr('categories.rank'),
      tr('categories.random_short'),
      tr('categories.recommend'),
      tr('categories.game_short'),
    ];
    const icons = [
      Icons.category_outlined,
      Icons.leaderboard_outlined,
      Icons.casino_outlined,
      Icons.recommend_outlined,
      Icons.sports_esports_outlined,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final showIcon = _fitsIconAndText(
          context,
          labels,
          constraints.maxWidth,
        );
        final scheme = Theme.of(context).colorScheme;
        return SizedBox(
          height: 46,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (showIcon) ...[
                              Icon(
                                icons[i],
                                size: 16,
                                color: i == index
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: i == index
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: i == index
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: i == index ? 18 : 0,
                          height: 3,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  bool _fitsIconAndText(
    BuildContext context,
    List<String> labels,
    double maxWidth,
  ) {
    const style = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
    final scaler = MediaQuery.textScalerOf(context);
    var needed = 16.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      needed += 16 + 4 + painter.width + 12;
    }
    return needed <= maxWidth;
  }
}

class CategoriesItem {
  final Widget icon;
  final String title;
  final Function() onTap;
  final bool convert;

  const CategoriesItem(
    this.icon,
    this.title,
    this.onTap, {
    this.convert = false,
  });
}
