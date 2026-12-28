import 'dart:convert';

import 'package:pikapika/i18.dart';
import 'package:flutter/material.dart';
import 'package:pikapika/basic/Common.dart';
import 'package:pikapika/basic/Entities.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/basic/config/AutoDeleteDownloadOnUnfavorite.dart';
import 'package:pikapika/basic/config/AutoDownloadOnFavorite.dart';
import 'package:pikapika/basic/config/DisableAutoDownloadOnMobile.dart';
import 'package:pikapika/basic/config/HideOnlineFavorite.dart';
import 'package:pikapika/basic/config/IsPro.dart';
import 'package:pikapika/basic/config/ContentConvert.dart';
import 'package:pikapika/basic/config/WebDav.dart';
import 'package:pikapika/basic/connect.dart';

/// 详情标题栏上的喜欢 / 收藏按钮。
class ComicDetailActions extends StatefulWidget {
  final ComicSimple info;
  final bool liked;
  final bool favourite;

  const ComicDetailActions({
    Key? key,
    required this.info,
    required this.liked,
    required this.favourite,
  }) : super(key: key);

  @override
  State<ComicDetailActions> createState() => _ComicDetailActionsState();
}

class _ComicDetailActionsState extends State<ComicDetailActions> {
  bool _favouriteLoading = false;
  bool _likeLoading = false;
  bool _localFavoriteLoading = false;
  bool? _liked;
  bool? _favourite;
  LocalFavoriteComic? _localFavoriteComic;

  @override
  void initState() {
    super.initState();
    if (useLocalFavorite) {
      _loadLocalFavoriteStatus();
    }
  }

  Future<void> _loadLocalFavoriteStatus() async {
    try {
      _localFavoriteComic = await method.getLocalFavoriteComic(widget.info.id);
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      print("Load local favorite status error: $e");
    }
  }

  String _encodeComicSimpleInfo(ComicSimple info) {
    return jsonEncode({
      "_id": info.id,
      "title": info.title,
      "author": info.author,
      "pagesCount": info.pagesCount,
      "epsCount": info.epsCount,
      "finished": info.finished,
      "categories": info.categories,
      "likesCount": info.likesCount,
      "thumb": {
        "originalName": info.thumb.originalName,
        "fileServer": info.thumb.fileServer,
        "path": info.thumb.path,
      },
    });
  }

  @override
  Widget build(BuildContext context) {
    final like = _liked ?? widget.liked;
    final favourite = hideOnlineFavorite ? null : (_favourite ?? widget.favourite);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _likeLoading
            ? const IconButton(onPressed: null, icon: Icon(Icons.sync))
            : IconButton(
                tooltip: like ? '取消喜欢' : '喜欢',
                onPressed: _changeLike,
                icon: Icon(like ? Icons.favorite : Icons.favorite_border),
              ),
        if (useLocalFavorite)
          _localFavoriteLoading
              ? const IconButton(onPressed: null, icon: Icon(Icons.sync))
              : IconButton(
                  tooltip: '本地收藏',
                  onPressed: _changeLocalFavorite,
                  icon: Icon(
                    _localFavoriteComic != null
                        ? Icons.folder_special
                        : Icons.folder_open,
                  ),
                ),
        if (favourite != null)
          _favouriteLoading
              ? const IconButton(onPressed: null, icon: Icon(Icons.sync))
              : IconButton(
                  tooltip: favourite ? '取消收藏' : '收藏',
                  onPressed: _changeFavourite,
                  icon: Icon(
                    favourite ? Icons.bookmark : Icons.bookmark_border,
                  ),
                ),
      ],
    );
  }

  Future _changeFavourite() async {
    setState(() {
      _favouriteLoading = true;
    });
    try {
      var rst = await method.switchFavourite(widget.info.id);
      final isNowFavourite = !rst.startsWith("un");
      setState(() {
        _favourite = isNowFavourite;
      });
      if (isNowFavourite) {
        await _maybeAutoDownloadOnFavorite();
      } else {
        await _maybeAutoDeleteOnUnfavorite();
      }
    } finally {
      setState(() {
        _favouriteLoading = false;
      });
    }
  }

  Future<void> _maybeAutoDownloadOnFavorite() async {
    if (!autoDownloadOnFavorite()) {
      return;
    }
    if (!isPro) {
      defaultToast(context, tr('app.pro_required'));
      return;
    }
    try {
      if (disableAutoDownloadOnMobile() && await isMobileNetwork()) {
        return;
      }
      await method.downloadAll([widget.info.id]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('local_favorite.download_failed'))),
        );
      }
    }
  }

  Future<void> _maybeAutoDeleteOnUnfavorite() async {
    if (!autoDeleteDownloadOnUnfavorite()) {
      return;
    }
    try {
      await method.deleteDownloadComic(widget.info.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('local_favorite.remove_failed'))),
        );
      }
    }
  }

  Future _changeLike() async {
    setState(() {
      _likeLoading = true;
    });
    try {
      var rst = await method.switchLike(widget.info.id);
      setState(() {
        _liked = !rst.startsWith("un");
      });
    } finally {
      setState(() {
        _likeLoading = false;
      });
    }
  }

  Future<void> _changeLocalFavorite() async {
    if (_localFavoriteComic != null) {
      // 已收藏，显示确认删除对话框
      bool? confirm = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text(tr('local_favorite.remove_confirm_title')),
            content: Text(tr('local_favorite.remove_confirm_content')),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop(false);
                },
                child: Text(tr('app.cancel')),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop(true);
                },
                child: Text(tr('app.confirm')),
              ),
            ],
          );
        },
      );

      if (confirm == true) {
        setState(() {
          _localFavoriteLoading = true;
        });
        try {
          await method.removeLocalFavoriteComic(widget.info.id);
          setState(() {
            _localFavoriteComic = null;
          });
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr('local_favorite.remove_failed'))),
            );
          }
        } finally {
          setState(() {
            _localFavoriteLoading = false;
          });
        }
      }
    } else {
      // 未收藏，显示文件夹选择对话框
      await _showFolderSelector();
    }
  }

  Future<void> _showFolderSelector() async {
    setState(() {
      _localFavoriteLoading = true;
    });

    try {
      List<LocalFavoriteFolder> folders = await method.listLocalFavoriteFolders();
      int folderCount = await method.countLocalFavoriteFolders();

      if (!mounted) return;

      setState(() {
        _localFavoriteLoading = false;
      });

      // 显示文件夹选择对话框
      String? selectedFolderId = await showDialog<String>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text(tr('local_favorite.select_folder')),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.folder_special),
                    title: Text(tr('local_favorite.all_folders')),
                    onTap: () {
                      Navigator.of(context).pop('__ALL__');
                    },
                  ),
                  const Divider(),
                  if (folders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(tr('local_favorite.no_folders')),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      itemCount: folders.length,
                      itemBuilder: (context, index) {
                        final folder = folders[index];
                        return ListTile(
                          leading: const Icon(Icons.folder),
                          title: CcText(folder.name),
                          onTap: () {
                            Navigator.of(context).pop(folder.id);
                          },
                        );
                      },
                    ),
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.create_new_folder,
                      color: (isPro || folderCount < 3) ? null : Colors.grey,
                    ),
                    title: Text(
                      tr('local_favorite.new_folder') +
                          (isPro || folderCount < 3 ? "" : " (${tr('app.pro')})"),
                      style: TextStyle(
                        color: (isPro || folderCount < 3) ? null : Colors.grey,
                      ),
                    ),
                    onTap: () async {
                      if (!isPro && folderCount >= 3) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('local_favorite.folder_limit_reached')),
                          ),
                        );
                        return;
                      }
                      Navigator.of(context).pop('__CREATE_NEW__');
                    },
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: Text(tr('app.cancel')),
              ),
            ],
          );
        },
      );

      if (selectedFolderId == '__ALL__') {
        await _addToFolder("");
      } else if (selectedFolderId == '__CREATE_NEW__') {
        // 创建新文件夹
        await _createNewFolder();
      } else if (selectedFolderId != null) {
        // 添加到选中的文件夹
        await _addToFolder(selectedFolderId);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _localFavoriteLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('local_favorite.load_failed'))),
        );
      }
    }
  }

  Future<void> _createNewFolder() async {
    String? folderName = await showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        final controller = TextEditingController();
        return AlertDialog(
          title: Text(tr('local_favorite.new_folder')),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: tr('local_favorite.folder_name'),
            ),
            autofocus: true,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(tr('app.cancel')),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(controller.text.trim());
              },
              child: Text(tr('app.confirm')),
            ),
          ],
        );
      },
    );

    if (folderName != null && folderName.isNotEmpty) {
      setState(() {
        _localFavoriteLoading = true;
      });

      try {
        LocalFavoriteFolder folder = await method.createLocalFavoriteFolder(folderName);
        await _addToFolder(folder.id);
      } catch (e) {
        if (mounted) {
          setState(() {
            _localFavoriteLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('local_favorite.create_folder_failed'))),
          );
        }
      }
    }
  }

  Future<void> _addToFolder(String folderId) async {
    setState(() {
      _localFavoriteLoading = true;
    });

    try {
      await method.addLocalFavoriteComic(
        widget.info.id,
        folderId,
        info: _encodeComicSimpleInfo(widget.info),
      );
      await _loadLocalFavoriteStatus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('local_favorite.add_success'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('local_favorite.add_failed'))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _localFavoriteLoading = false;
        });
      }
    }
  }
}
