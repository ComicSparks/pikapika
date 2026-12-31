import 'package:flutter/material.dart';
import 'package:pikapika/i18.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/config/Address.dart';
import 'package:pikapika/basic/config/HideMeShelfNav.dart';
import 'package:pikapika/basic/config/HideOnlineFavorite.dart';
import 'package:pikapika/basic/config/HiddenFdIcon.dart';
import 'package:pikapika/basic/config/HiddenSubIcon.dart';
import 'package:pikapika/basic/config/ImageAddress.dart';
import 'package:pikapika/basic/config/ListLayout.dart';
import 'package:pikapika/basic/config/ShadowCategories.dart';
import 'package:pikapika/basic/config/ShadowCategoriesMode.dart';
import 'package:pikapika/basic/config/TagFavorite.dart';
import 'package:pikapika/basic/config/UseApiLoadImage.dart';
import 'package:pikapika/screens/TagFavoriteScreen.dart';
import 'package:pikapika/basic/config/Version.dart';
import 'package:pikapika/screens/AboutScreen.dart';
import 'package:pikapika/screens/AccountScreen.dart';
import 'package:pikapika/screens/LocalFavoriteScreen.dart';
import 'package:pikapika/screens/ProScreen.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/basic/config/WebDav.dart';
import 'package:pikapika/screens/components/RecommendLinksPanel.dart';

import '../basic/config/IconLoading.dart';
import '../basic/config/IsPro.dart';
import 'SettingsScreen.dart';
import 'ComicSubscribesScreen.dart';
import 'components/AppNav.dart';
import 'components/Badge.dart';
import 'components/CommonData.dart';
import 'components/FloatingTabBar.dart';
import 'components/MeStyle.dart';
import 'components/UserProfileCard.dart';

// 个人空间页面
class SpaceScreen extends StatefulWidget {
  const SpaceScreen({Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _SpaceScreenState();
}

class _SpaceScreenState extends State<SpaceScreen> {
  @override
  void initState() {
    versionEvent.subscribe(_onEvent);
    proEvent.subscribe(_onEvent);
    hiddenFdIconEvent.subscribe(_onEvent);
    hiddenSubIconEvent.subscribe(_onEvent);
    hideMeShelfNavEvent.subscribe(_onEvent);
    subscribedEvent.subscribe(_onEvent);
    useLocalFavoriteEvent.subscribe(_onEvent);
    hideOnlineFavoriteEvent.subscribe(_onEvent);
    tagFavoriteEnableEvent.subscribe(_onEvent);
    super.initState();
  }

  @override
  void dispose() {
    versionEvent.unsubscribe(_onEvent);
    proEvent.unsubscribe(_onEvent);
    hiddenFdIconEvent.unsubscribe(_onEvent);
    hiddenSubIconEvent.unsubscribe(_onEvent);
    hideMeShelfNavEvent.unsubscribe(_onEvent);
    subscribedEvent.unsubscribe(_onEvent);
    useLocalFavoriteEvent.unsubscribe(_onEvent);
    hideOnlineFavoriteEvent.unsubscribe(_onEvent);
    tagFavoriteEnableEvent.unsubscribe(_onEvent);
    super.dispose();
  }

  void _onEvent(dynamic a) {
    setState(() {});
  }

  Widget? _subscribeBadge() {
    final count = comicSubscribeNewCount();
    if (count <= 0) return null;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: Colors.red.shade400,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top + 8,
          bottom: FloatingTabScope.of(context),
        ),
        children: [
          const UserProfileCard(),
          if (!hideMeShelfNav) ...[
            const SizedBox(height: 12),
            MeCardGroup(
              children: [
                MeRow(
                  icon: Icons.favorite_outline,
                  color: accent,
                  label: tr('app.online_favorite'),
                  onTap: () => goShelfTab(0),
                ),
                MeRow(
                  icon: Icons.download_outlined,
                  color: accent,
                  label: tr('app.offline_download'),
                  onTap: () => goShelfTab(1),
                ),
                MeRow(
                  icon: Icons.history,
                  color: accent,
                  label: tr('app.view_history'),
                  onTap: () => goShelfTab(2),
                ),
                if (!hiddenSubIcon)
                  MeRow(
                    icon: Icons.notifications_outlined,
                    color: accent,
                    label: tr('screen.comic_subscribes.update_reminder'),
                    badge: _subscribeBadge(),
                    onTap: () => goShelfTab(3),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          MeCardGroup(
            children: [
              MeRow(
                icon: Icons.logout,
                color: Colors.red.shade400,
                label: tr('screen.space.logout'),
                onTap: () async {
                  bool result = await confirmDialog(
                    context,
                    tr('screen.space.logout'),
                    tr('screen.space.logout_confirm'),
                  );
                  if (result) {
                    await method.clearToken();
                    await method.setPassword("");
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      mixRoute(builder: (context) => const AccountScreen()),
                    );
                  }
                },
              ),
            ],
          ),
          const RecommendLinksPanel(),
          if (useLocalFavorite || tagFavoriteEnable) ...[
            const SizedBox(height: 12),
            MeCardGroup(
              children: [
                if (useLocalFavorite)
                  MeRow(
                    icon: Icons.folder_special_outlined,
                    color: accent,
                    label: tr('local_favorite.title'),
                    onTap: () {
                      Navigator.push(
                        context,
                        mixRoute(
                          builder: (context) => const LocalFavoriteScreen(),
                        ),
                      );
                    },
                  ),
                if (tagFavoriteEnable)
                  MeRow(
                    icon: Icons.sell_outlined,
                    color: accent,
                    label: tr('tag_favorite.title'),
                    onTap: () {
                      Navigator.push(
                        context,
                        mixRoute(
                          builder: (context) => const TagFavoriteScreen(),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
          const MeGroupLabel('浏览'),
          MeCardGroup(
            children: [
              MePopupRow<int>(
                icon: Icons.view_quilt_outlined,
                color: accent,
                label: tr('app.display'),
                itemBuilder: (context) => [
                  PopupMenuItem<int>(
                    value: 0,
                    child: ListTile(
                      leading: const Icon(Icons.view_quilt),
                      title: Text(tr('components.common.display_mode')),
                    ),
                  ),
                  PopupMenuItem<int>(
                    value: 1,
                    child: ListTile(
                      leading: const Icon(Icons.do_not_disturb_on_outlined),
                      title: Text(tr('components.common.shadow_mode')),
                    ),
                  ),
                  PopupMenuItem<int>(
                    value: 2,
                    child: ListTile(
                      leading: const Icon(Icons.hide_source),
                      title: Text(tr('components.common.shadow_list')),
                    ),
                  ),
                ],
                onSelected: (value) {
                  switch (value) {
                    case 0:
                      chooseListLayout(context);
                      break;
                    case 1:
                      chooseShadowCategoriesMode(context);
                      break;
                    case 2:
                      chooseShadowCategories(context);
                      break;
                  }
                },
              ),
              MePopupRow<int>(
                icon: Icons.share_outlined,
                color: accent,
                label: tr('settings.network'),
                itemBuilder: (context) => [
                  PopupMenuItem<int>(
                    value: 0,
                    child: ListTile(
                      leading: const Icon(Icons.share),
                      title: Text(
                        '${tr('net.address')} (${currentAddressName()})',
                      ),
                    ),
                  ),
                  PopupMenuItem<int>(
                    value: 1,
                    child: ListTile(
                      leading: const Icon(Icons.image_search),
                      title: Text(
                        '${tr('net.image_address')} (${currentImageAddressName()})',
                      ),
                    ),
                  ),
                  PopupMenuItem<int>(
                    value: 2,
                    child: ListTile(
                      leading: const Icon(Icons.network_ping),
                      title: Text(
                        '${tr('net.use_api_load_image')} (${currentUseApiLoadImageName()})',
                      ),
                    ),
                  ),
                ],
                onSelected: (value) async {
                  switch (value) {
                    case 0:
                      await chooseAddressAndSwitch(context);
                      break;
                    case 1:
                      await chooseImageAddress(context);
                      break;
                    case 2:
                      await chooseUseApiLoadImage(context);
                      break;
                  }
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
          const MeGroupLabel('系统'),
          MeCardGroup(
            children: [
              if (!hiddenFdIcon)
                MeRow(
                  icon: isPro
                      ? Icons.offline_bolt
                      : Icons.offline_bolt_outlined,
                  color: Colors.orange.shade700,
                  label: isPro ? '发电中' : '发电',
                  onTap: () {
                    Navigator.of(context).push(
                      mixRoute(
                        builder: (BuildContext context) {
                          return const ProScreen();
                        },
                      ),
                    );
                  },
                ),
              MeRow(
                icon: Icons.settings_outlined,
                color: accent,
                label: tr('settings.settings'),
                onTap: () {
                  Navigator.push(
                    context,
                    mixRoute(builder: (context) => const SettingsScreen()),
                  );
                },
              ),
              MeRow(
                icon: Icons.info_outline,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                label: tr('screen.about.title'),
                badge: latestVersion() == null
                    ? null
                    : const Badged(
                        badge: "1",
                        child: SizedBox(width: 8, height: 8),
                      ),
                onTap: () {
                  Navigator.push(
                    context,
                    mixRoute(builder: (context) => const AboutScreen()),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
