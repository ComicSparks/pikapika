import 'package:event/event.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Navigator.dart';
import 'package:pikapika/basic/config/HiddenSubIcon.dart';
import 'package:pikapika/i18.dart';
import 'package:pikapika/screens/components/CommonData.dart';

import 'ComicSubscribesScreen.dart';
import 'DownloadListScreen.dart';
import 'FavouritePaperScreen.dart';
import 'ViewLogsScreen.dart';
import 'components/AppNav.dart';
import 'components/ShelfTabs.dart';

class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key});

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> with RouteAware {
  int _tab = 0;
  bool _visible = false;
  final _loaded = <int>{0};
  final _favouriteKey = GlobalKey<FavouritePaperScreenState>();
  final _downloadKey = GlobalKey<DownloadListScreenState>();
  final _viewLogsKey = GlobalKey<ViewLogsScreenState>();
  final _subscribesKey = GlobalKey<ComicSubscribesScreenState>();

  @override
  void initState() {
    super.initState();
    hiddenSubIconEvent.subscribe(_onEvent);
    subscribedEvent.subscribe(_onEvent);
    shelfTabEvent.subscribe(_onShelfTab);
    if (!hiddenSubIcon) updateSubscribed();
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    hiddenSubIconEvent.unsubscribe(_onEvent);
    subscribedEvent.unsubscribe(_onEvent);
    shelfTabEvent.unsubscribe(_onShelfTab);
    super.dispose();
  }

  void _onShelfTab(ShelfTabEventArgs? args) {
    if (!mounted || args == null) return;
    var tab = args.tab;
    if (hiddenSubIcon && tab == 3) tab = 0;
    _onTabChanged(tab);
  }

  void _onEvent(EventArgs? args) {
    if (!mounted) return;
    setState(() {
      if (hiddenSubIcon && _tab == 3) _tab = 0;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) {
      routeObserver.subscribe(this, route);
    }
    // IndexedStack keeps offstage tabs alive with Visibility.maintain,
    // so TickerMode stays enabled. Visibility.of tracks the selected tab.
    final visible = Visibility.of(context);
    if (visible && !_visible) {
      _reloadLoadedTabs();
    }
    _visible = visible;
  }

  @override
  void didPopNext() {
    if (_visible) {
      _reloadLoadedTabs();
    }
  }

  void _reloadTab(int tab) {
    switch (tab) {
      case 0:
        _favouriteKey.currentState?.reload();
        break;
      case 1:
        _downloadKey.currentState?.reload();
        break;
      case 2:
        _viewLogsKey.currentState?.reload();
        break;
      case 3:
        _subscribesKey.currentState?.reload();
        break;
    }
  }

  void _reloadLoadedTabs() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final tab in _loaded) {
        _reloadTab(tab);
      }
    });
  }

  List<String> _labels() {
    final labels = [
      tr('app.favorite_short'),
      tr('app.download_short'),
      tr('app.history_short'),
    ];
    if (!hiddenSubIcon) labels.add(tr('app.reminder'));
    return labels;
  }

  void _onTabChanged(int i) {
    final alreadyLoaded = _loaded.contains(i);
    setState(() {
      _tab = i;
      _loaded.add(i);
    });
    if (!alreadyLoaded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reloadTab(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = comicSubscribeNewCount();
    final labels = _labels();
    final badges = List<String?>.filled(labels.length, null);
    if (!hiddenSubIcon && count > 0) {
      badges[labels.length - 1] = count > 99 ? '99+' : '$count';
    }
    return Scaffold(
      body: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          SizedBox(
            height: 50,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: ShelfTextTabs(
                labels: labels,
                badges: badges,
                index: _tab.clamp(0, labels.length - 1),
                onChanged: _onTabChanged,
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                FavouritePaperScreen(key: _favouriteKey, embedded: true),
                _loaded.contains(1)
                    ? DownloadListScreen(key: _downloadKey, embedded: true)
                    : const SizedBox.shrink(),
                _loaded.contains(2)
                    ? ViewLogsScreen(key: _viewLogsKey, embedded: true)
                    : const SizedBox.shrink(),
                if (!hiddenSubIcon)
                  _loaded.contains(3)
                      ? ComicSubscribesScreen(
                          key: _subscribesKey,
                          embedded: true,
                        )
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
