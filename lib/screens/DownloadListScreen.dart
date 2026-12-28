import 'dart:async';
import 'dart:math';

import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'components/flutter_search_bar.dart' as fsb;
import 'package:pikapika/basic/Channels.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/screens/DownloadExportGroupScreen.dart';
import '../basic/config/IconLoading.dart';
import 'DownloadImportScreen.dart';
import 'DownloadInfoScreen.dart';
import 'components/ContentLoading.dart';
import 'components/DownloadInfoCard.dart';
import 'components/ListView.dart';
import 'components/RightClickPop.dart';

// 下载列表
class DownloadListScreen extends StatefulWidget {
  final bool embedded;

  const DownloadListScreen({this.embedded = false, Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => DownloadListScreenState();
}

class DownloadListScreenState extends State<DownloadListScreen> {
  String _search = "";
  bool _selecting = false;
  List<String> _selectingList = [];
  List<String> _selectable = [];
  String _filterCustomFolder = "";
  List<String> _folderList = [];
  /// false: 下载时间倒序；true: 阅读时间倒序
  bool _sortByViewTime = false;
  Map<String, String> _lastViewTimes = {};

  late final fsb.SearchBar _searchBar = fsb.SearchBar(
    hintText: tr('screen.download_list.search_download'),
    inBar: false,
    setState: setState,
    onSubmitted: (value) {
      _search = value;
      _reloadList();
      setState(() {});
      _searchBar.controller.text = value;
    },
    buildDefaultAppBar: (BuildContext context) {
      final theme = Theme.of(context);
      final appBarIconColor = theme.appBarTheme.foregroundColor ?? Colors.white;
      if (_selecting) {
        return AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios),
            onPressed: () {
              if (_selecting) {
                setState(() {
                  _selecting = false;
                  _selectingList = [];
                });
              } else {
                Navigator.pop(context);
              }
            },
          ),
          title: Text(tr('screen.download_list.multi_select_operation')),
          actions: [
            _selectingCancelButton(appBarIconColor),
            _selectingMoveButton(appBarIconColor),
            _selectingDeleteButton(appBarIconColor),
            _selectAllButton(appBarIconColor),
          ],
        );
      }

      return AppBar(
        title: Text(_search == ""
            ? tr('screen.download_list.download_list')
            : (tr('screen.download_list.search_download') + ' - $_search')),
        actions: [
          _sortButton(appBarIconColor),
          IconButton(
            onPressed: () => _searchBar.beginSearch(context),
            icon: Icon(
              Icons.search,
              size: 18,
              color: appBarIconColor,
            ),
          ),
          _toSelectingButton(appBarIconColor),
          _customFolderButton(appBarIconColor),
          _fileButton(appBarIconColor),
          Container(width: 10),
          pauseButton(appBarIconColor),
        ],
      );
    },
  );

  DownloadComic? _downloading;
  late bool _downloadRunning = false;
  late Future<List<DownloadComic>> _f = _fetchDownloads();

  List<DownloadComic> _data = [];
  bool _loadedOnce = false;
  final Set<String> _deletingIds = {};

  bool _isDeleting(DownloadComic comic) {
    return comic.deleting || _deletingIds.contains(comic.id);
  }

  void _onMessageChange(AppEvent event) {
    if (event case AppEvent_Download(:final comic)) {
      final known = _data.any((e) => e.id == comic.id);
      setState(() {
        _downloading = comic;
      });
      if (!known) {
        reload();
      }
    }
  }

  Future<void> reload() async {
    _reloadList();
    if (mounted) setState(() {});
    await _f;
  }

  @override
  void initState() {
    registerEvent(_onMessageChange, "DOWNLOAD");
    method
        .downloadRunning()
        .then((val) => setState(() => _downloadRunning = val));
    method.allCustomFolders().then((value) {
      setState(() {
        _folderList = value.where((e) => e.isNotEmpty).toList();
      });
    });
    super.initState();
  }

  @override
  void dispose() {
    unregisterEvent(_onMessageChange);
    super.dispose();
  }

  Widget _selectAllButton(Color appBarIconColor) {
    return IconButton(
      icon: Icon(
        Icons.select_all,
        size: 18,
        color: appBarIconColor,
      ),
      onPressed: () async {
        setState(() {
          if (_selectingList.length >= _selectable.length) {
            _selectingList.clear();
          } else {
            _selectingList.clear();
            _selectingList.addAll(_selectable);
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder(
        future: _f,
        builder: (BuildContext context,
            AsyncSnapshot<List<DownloadComic>> snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !_loadedOnce) {
            return ContentLoading(label: tr('app.loading'));
          }

          if (snapshot.hasError && !_loadedOnce) {
            print("${snapshot.error}");
            print("${snapshot.stackTrace}");
            return Center(child: Text(tr('app.loading_failed')));
          }

          var data = List<DownloadComic>.of(snapshot.data ?? _data);
          _data = data;
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError) {
            _loadedOnce = true;
          }
          if (_downloading != null) {
            for (var i = 0; i < data.length; i++) {
              if (_downloading!.id == data[i].id) {
                data[i] = _downloading!;
              }
            }
          }

          if (_selecting) {
            return ListView(
              children: [
                ...data.map(selectingWidget),
              ],
            );
          }

          return RefreshIndicator(
            onRefresh: reload,
            child: PikaListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                ...data.map(downloadWidget),
              ],
            ),
          );
        },
      );
    final screen = widget.embedded
        ? Column(
            children: [
              if (_searchBar.isSearching.value)
                SizedBox(
                  height: kToolbarHeight,
                  child: _searchBar.build(context),
                )
              else
                _embeddedToolbar(),
              Expanded(child: body),
            ],
          )
        : Scaffold(
            appBar: _searchBar.build(context),
            body: body,
          );
    var w = rightClickPop(
      child: screen,
      context: context,
      canPop: !widget.embedded,
    );
    return WillPopScope(
      onWillPop: () async {
        if (_selecting) {
          setState(() {
            _selecting = false;
            _selectingList = [];
          });
          return false;
        }
        return true;
      },
      child: w,
    );
  }

  Widget _embeddedToolbar() {
    final color = Theme.of(context).iconTheme.color ??
        Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          const Spacer(),
          if (_selecting) ...[
            _selectingCancelButton(color),
            _selectingMoveButton(color),
            _selectingDeleteButton(color),
            _selectAllButton(color),
          ] else ...[
            _sortButton(color),
            IconButton(
              tooltip: tr('screen.download_list.search_download'),
              onPressed: () => _searchBar.beginSearch(context),
              icon: Icon(Icons.search, size: 18, color: color),
            ),
            _toSelectingButton(color),
            IconButton(
              tooltip: _customFolderName(),
              onPressed: _chooseCustomFolder,
              icon: Icon(Icons.folder, size: 18, color: color),
            ),
            PopupMenuButton<int>(
              tooltip: tr('screen.download_list.file'),
              icon: Icon(Icons.drive_file_move, size: 18, color: color),
              itemBuilder: (BuildContext context) => <PopupMenuItem<int>>[
                PopupMenuItem<int>(
                  value: 0,
                  child: ListTile(
                    leading: const Icon(Icons.read_more),
                    title: Text(tr('screen.download_list.import')),
                  ),
                ),
                PopupMenuItem<int>(
                  value: 1,
                  child: ListTile(
                    leading: const Icon(Icons.save_alt),
                    title: Text(tr('screen.download_list.export')),
                  ),
                ),
              ],
              onSelected: _onFileMenuSelected,
            ),
            PopupMenuButton<int>(
              tooltip: _downloadRunning
                  ? tr('screen.download_list.downloading')
                  : tr('screen.download_list.paused'),
              icon: Icon(
                _downloadRunning
                    ? Icons.compare_arrows_sharp
                    : Icons.schedule_send,
                size: 18,
                color: color,
              ),
              itemBuilder: (BuildContext context) => <PopupMenuItem<int>>[
                PopupMenuItem<int>(
                  value: 0,
                  child: ListTile(
                    leading: const Icon(Icons.compare_arrows_sharp),
                    title: Text(_downloadRunning
                        ? tr('screen.download_list.pause_download')
                        : tr('screen.download_list.start_download')),
                  ),
                ),
                PopupMenuItem<int>(
                  value: 1,
                  child: ListTile(
                    leading: const Icon(Icons.sync_problem),
                    title: Text(tr('screen.download_list.resume_failed')),
                  ),
                ),
              ],
              onSelected: _onPauseMenuSelected,
            ),
          ],
        ],
      ),
    );
  }

  Widget _sortButton(Color appBarIconColor) {
    return IconButton(
      onPressed: () async {
        final choose = await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return SimpleDialog(
              title: Text(tr('screen.download_list.sort')),
              children: [
                _sortOption(
                  label: tr('screen.download_list.sort_by_download_time'),
                  selected: !_sortByViewTime,
                  value: false,
                ),
                _sortOption(
                  label: tr('screen.download_list.sort_by_view_time'),
                  selected: _sortByViewTime,
                  value: true,
                ),
              ],
            );
          },
        );
        if (choose != null && choose != _sortByViewTime) {
          _sortByViewTime = choose;
          _reloadList();
          setState(() {});
        }
      },
      icon: Icon(
        Icons.sort,
        size: 18,
        color: appBarIconColor,
      ),
    );
  }

  SimpleDialogOption _sortOption({
    required String label,
    required bool selected,
    required bool value,
  }) {
    return SimpleDialogOption(
      onPressed: () => Navigator.of(context).pop(value),
      child: Row(
        children: [
          Icon(
            selected ? Icons.check_circle : Icons.circle_outlined,
            size: 20,
            color: selected
                ? Theme.of(context).colorScheme.secondary
                : Theme.of(context).disabledColor,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }

  Future<void> _chooseCustomFolder() async {
    String? choose = await chooseListDialog(
        context, tr('screen.download_list.select_folder'), [
      tr('app.all'),
      ..._folderList,
    ]);
    if (choose != null) {
      if (choose == tr('app.all')) {
        choose = "";
      }
      _filterCustomFolder = choose;
      _reloadList();
      setState(() {});
    }
  }

  Widget _customFolderButton(Color appBarIconColor) {
    return IconButton(
        onPressed: _chooseCustomFolder,
        icon: Column(
          children: [
            Expanded(child: Container()),
            Icon(
              Icons.folder,
              size: 18,
              color: appBarIconColor,
            ),
            Text(
              _customFolderName(),
              style: TextStyle(fontSize: 14, color: appBarIconColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Expanded(child: Container()),
          ],
        ));
  }

  String _customFolderName() {
    if (_filterCustomFolder == "") {
      return tr('app.all');
    }
    return _filterCustomFolder;
  }

  Widget downloadWidget(DownloadComic e) {
    return InkWell(
      onTap: () {
        if (_isDeleting(e)) {
          return;
        }
        Navigator.push(
          context,
          mixRoute(
            builder: (context) => DownloadInfoScreen(
              comicId: e.id,
              comicTitle: e.title,
            ),
          ),
        );
      },
      onLongPress: () async {
        String? action =
            await chooseListDialog(context, e.title, [tr('app.delete')]);
        if (action == tr('app.delete')) {
          await method.deleteDownloadComic(e.id);
          setState(() => _deletingIds.add(e.id));
        }
      },
      child: DownloadInfoCard(
        task: e,
        downloading: _downloading != null && _downloading!.id == e.id,
      ),
    );
  }

  Widget selectingWidget(DownloadComic e) {
    return InkWell(
      onTap: () {
        if (_isDeleting(e)) {
          defaultToast(context,
              tr('screen.download_list.download_already_in_delete_queue'));
          return;
        } else {
          if (_selectingList.contains(e.id)) {
            setState(() {
              _selectingList.remove(e.id);
            });
          } else {
            setState(() {
              _selectingList.add(e.id);
            });
          }
        }
      },
      child: Stack(
        children: [
          DownloadInfoCard(
            task: e,
            downloading: _downloading != null && _downloading!.id == e.id,
          ),
          SizedBox(
            height: imageHeight,
            child: Align(
              alignment: Alignment.bottomRight,
              child: Container(
                margin: const EdgeInsets.only(top: 5),
                padding: const EdgeInsets.only(right: 10, left: 5),
                decoration: BoxDecoration(
                  color: Colors.grey.shade500.withOpacity(.1),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(5),
                    bottomLeft: Radius.circular(5),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    _selectingList.contains(e.id)
                        ? Icons.check_circle_sharp
                        : Icons.circle_outlined,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onFileMenuSelected(int a) async {
    if (a == 0) {
      await Navigator.push(
        context,
        mixRoute(
          builder: (context) => const DownloadImportScreen(),
        ),
      );
      _reloadList();
      setState(() {});
    } else if (a == 1) {
      await Navigator.push(
        context,
        mixRoute(
          builder: (context) => const DownloadExportGroupScreen(),
        ),
      );
    }
  }

  Widget _fileButton(Color appBarIconColor) {
    return PopupMenuButton<int>(
      itemBuilder: (BuildContext context) => <PopupMenuItem<int>>[
        PopupMenuItem<int>(
          value: 0,
          child: ListTile(
            leading: const Icon(Icons.read_more),
            title: Text(tr('screen.download_list.import')),
          ),
        ),
        PopupMenuItem<int>(
          value: 1,
          child: ListTile(
            leading: const Icon(Icons.save_alt),
            title: Text(tr('screen.download_list.export')),
          ),
        ),
      ],
      onSelected: _onFileMenuSelected,
      child: Column(
        children: [
          Expanded(child: Container()),
          Icon(
            Icons.drive_file_move,
            size: 18,
            color: appBarIconColor,
          ),
          Text(
            tr('screen.download_list.file'),
            style: TextStyle(fontSize: 14, color: appBarIconColor),
          ),
          Expanded(child: Container()),
        ],
      ),
    );
  }

  Future<void> _onPauseMenuSelected(int a) async {
    if (a == 0) {
      await _onPauseChangeClick();
    } else if (a == 1) {
      await method.resetFailed();
      _reloadList();
      setState(() {});
      defaultToast(context, tr('screen.download_list.resume_failed_desc'));
    }
  }

  Future<void> _onPauseChangeClick() async {
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(tr('screen.download_list.download_task')),
          content: Text(
            _downloadRunning
                ? tr('screen.download_list.pause_download')
                : tr('screen.download_list.start_download'),
          ),
          actions: [
            MaterialButton(
              onPressed: () async {
                Navigator.pop(context);
              },
              child: Text(tr('app.cancel')),
            ),
            MaterialButton(
              onPressed: () async {
                Navigator.pop(context);
                var to = !_downloadRunning;
                await method.setDownloadRunning(to);
                setState(() {
                  _downloadRunning = to;
                });
              },
              child: Text(tr('app.confirm')),
            ),
          ],
        );
      },
    );
  }

  Widget pauseButton(Color appBarIconColor) {
    return PopupMenuButton<int>(
        itemBuilder: (BuildContext context) => <PopupMenuItem<int>>[
              PopupMenuItem<int>(
                value: 0,
                child: ListTile(
                  leading: const Icon(Icons.compare_arrows_sharp),
                  title: Text(_downloadRunning
                      ? tr('screen.download_list.pause_download')
                      : tr('screen.download_list.start_download')),
                ),
              ),
              PopupMenuItem<int>(
                value: 1,
                child: ListTile(
                  leading: const Icon(Icons.sync_problem),
                  title: Text(tr('screen.download_list.resume_failed')),
                ),
              ),
            ],
        onSelected: _onPauseMenuSelected,
        child: Column(
          children: [
            Expanded(child: Container()),
            Icon(
              _downloadRunning
                  ? Icons.compare_arrows_sharp
                  : Icons.schedule_send,
              size: 18,
              color: appBarIconColor,
            ),
            Text(
              _downloadRunning
                  ? tr('screen.download_list.downloading')
                  : tr('screen.download_list.paused'),
              style: TextStyle(fontSize: 14, color: appBarIconColor),
            ),
            Expanded(child: Container()),
          ],
        ));
  }

  Future<List<DownloadComic>> _fetchDownloads() async {
    final value =
        await method.allDownloads(_search, customFolder: _filterCustomFolder);
    final sorted = await _sortDownloads(value);
    setState(() {
      _selecting = false;
      _selectingList = [];
      _selectable = sorted.map((e) => e.id).toList();
    });
    return sorted;
  }

  Future<List<DownloadComic>> _sortDownloads(List<DownloadComic> list) async {
    final data = List<DownloadComic>.of(list);
    if (_sortByViewTime) {
      try {
        final logs = await method.viewLogPage(0, 100000);
        _lastViewTimes = {for (final log in logs) log.id: log.lastViewTime};
      } catch (_) {
        _lastViewTimes = {};
      }
      data.sort((a, b) {
        final at = _lastViewTimes[a.id] ?? '';
        final bt = _lastViewTimes[b.id] ?? '';
        final cmp = bt.compareTo(at);
        if (cmp != 0) return cmp;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    } else {
      data.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return data;
  }

  void _reloadList() {
    _f = _fetchDownloads();
    method.allCustomFolders().then((value) {
      setState(() {
        _folderList = value.where((e) => e.isNotEmpty).toList();
      });
    });
  }

  Widget _selectingCancelButton(Color appBarIconColor) {
    return IconButton(
      onPressed: () {
        setState(() {
          _selecting = false;
          _selectingList = [];
        });
      },
      icon: Icon(Icons.cancel, color: appBarIconColor),
    );
  }

  Widget _selectingMoveButton(Color appBarIconColor) {
    return IconButton(
      onPressed: () async {
        var tmp = _selectingList;
        _selecting = false;
        _selectingList = [];
        setState(() {});
        if (tmp.isEmpty) {
          defaultToast(
              context, tr('screen.download_list.select_download_to_move'));
        } else {
          var moveToChoose = await chooseListDialog(
            context,
            tr('screen.download_list.move_download'),
            [
              tr('app.all'),
              ..._folderList,
              tr('screen.download_list.input_name')
            ],
            tips: tr('screen.download_list.empty_folder_will_be_deleted'),
          );
          if (moveToChoose == null) {
            return;
          }
          if (moveToChoose == tr('screen.download_list.input_name')) {
            String? name = await displayTextInputDialog(context,
                title: tr('screen.download_list.folder_name'),
                hint: tr('screen.download_list.please_input_folder_name'));
            if (name != null) {
              if (tr('app.all') != name &&
                  tr('screen.download_list.input_name') != name) {
                await method.moveDownloadComic(tmp, name);
                _reloadList();
                setState(() {});
              }
            }
          } else if (moveToChoose == tr('app.all')) {
            await method.moveDownloadComic(tmp, "");
            _reloadList();
            setState(() {});
          } else {
            await method.moveDownloadComic(tmp, moveToChoose);
            _reloadList();
            setState(() {});
          }
        }
      },
      icon: Icon(Icons.move_down, color: appBarIconColor),
    );
  }

  Widget _selectingDeleteButton(Color appBarIconColor) {
    return IconButton(
      onPressed: () async {
        var tmp = _selectingList;
        _selecting = false;
        _selectingList = [];
        setState(() {});
        if (tmp.isEmpty) {
          defaultToast(
              context, tr('screen.download_list.select_download_to_delete'));
        } else {
          if (await confirmDialog(
              context,
              tr('screen.download_list.delete_download'),
              tr('screen.download_list.delete_selected_download'))) {
            for (var id in tmp) {
              await method.deleteDownloadComic(id);
            }
            for (var i = 0; i < _data.length; i++) {
              if (tmp.contains(_data[i].id)) {
                _deletingIds.add(_data[i].id);
              }
            }
            _selecting = false;
            _selectingList = [];
            //_reloadList();
            setState(() {});
          }
        }
      },
      icon: Icon(Icons.delete, color: appBarIconColor),
    );
  }

  Widget _toSelectingButton(Color appBarIconColor) {
    return IconButton(
      onPressed: () {
        setState(() {
          _selecting = true;
          _selectingList = [];
        });
      },
      icon: Icon(
        Icons.rule,
        size: 18,
        color: appBarIconColor,
      ),
    );
  }
}
