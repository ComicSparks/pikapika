import 'dart:async';
import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_styled_toast/flutter_styled_toast.dart';
import 'package:pikapika/basic/config/Version.dart';
import 'package:pikapika/basic/config/WillPopNotice.dart';
import 'package:pikapika/screens/components/Badge.dart';
import 'package:pikapika/screens/components/TimeoutLock.dart';
import '../basic/Common.dart';
import 'CategoriesScreen.dart';
import 'ShelfScreen.dart';
import 'SpaceScreen.dart';
import 'components/AppNav.dart';
import 'components/FloatingTabBar.dart';

// MAIN UI 底部导航栏
class AppScreen extends StatefulWidget {
  const AppScreen({Key? key}) : super(key: key);

  @override
  State<AppScreen> createState() => _AppScreenState();
}

class _AppScreenState extends State<AppScreen> {
  late StreamSubscription<Uri> _linkSubscription;

  @override
  void initState() {
    versionEvent.subscribe(_onVersion);
    shelfTabEvent.subscribe(_onShelfTab);
    _linkSubscription = linkSubscript(context);
    super.initState();
    Future.delayed(Duration.zero, () async {
      versionPop(context);
      versionEvent.subscribe(_versionSub);
    });
  }

  @override
  void dispose() {
    versionEvent.unsubscribe(_onVersion);
    shelfTabEvent.unsubscribe(_onShelfTab);
    _linkSubscription.cancel();
    versionEvent.unsubscribe(_versionSub);
    super.dispose();
  }

  void _onShelfTab(ShelfTabEventArgs? args) {
    if (!mounted) return;
    _onItemTapped(1);
  }

  _versionSub(_) {
    versionPop(context);
  }

  void _onVersion(dynamic a) {
    setState(() {});
  }

  static const List<Widget> _widgetOptions = <Widget>[
    CategoriesScreen(),
    ShelfScreen(),
    SpaceScreen(),
  ];

  late int _selectedIndex = 0;

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = floatingTabShell(
      context: context,
      body: IndexedStack(index: _selectedIndex, children: _widgetOptions),
      index: _selectedIndex,
      onChanged: _onItemTapped,
      items: [
        FloatingTabItem(
          label: tr('app.browse'),
          icon: const Icon(Icons.public),
          activeIcon: const Icon(Icons.public),
        ),
        FloatingTabItem(
          label: tr('app.shelf'),
          icon: const Icon(Icons.collections_bookmark_outlined),
          activeIcon: const Icon(Icons.collections_bookmark),
        ),
        FloatingTabItem(
          label: tr('app.my'),
          icon: Badged(
            badge: latestVersion() == null ? null : "1",
            child: const Icon(Icons.face),
          ),
          activeIcon: Badged(
            badge: latestVersion() == null ? null : "1",
            child: const Icon(Icons.face),
          ),
        ),
      ],
    );
    return TimeoutLock(child: willPop(body));
  }

  int _noticeTime = 0;

  Widget willPop(Scaffold body) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (!willPopNotice()) {
          SystemNavigator.pop();
          return;
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        if (_noticeTime + 3000 > now) {
          SystemNavigator.pop();
          return;
        }
        _noticeTime = now;
        showToast(
          tr("screen.app.will_pop_notice"),
          context: context,
          position: StyledToastPosition.center,
          animation: StyledToastAnimation.scale,
          reverseAnimation: StyledToastAnimation.fade,
          duration: const Duration(seconds: 3),
          animDuration: const Duration(milliseconds: 300),
          curve: Curves.elasticOut,
          reverseCurve: Curves.linear,
        );
      },
      child: body,
    );
  }
}
