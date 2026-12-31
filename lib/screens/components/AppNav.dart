import 'package:event/event.dart';

/// 从「我的」页跳到书架指定页签。
class ShelfTabEventArgs extends EventArgs {
  final int tab;

  ShelfTabEventArgs(this.tab);
}

final shelfTabEvent = Event<ShelfTabEventArgs>();

void goShelfTab(int tab) {
  shelfTabEvent.broadcast(ShelfTabEventArgs(tab));
}
