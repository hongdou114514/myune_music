import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../page/playlist/playlist_content_notifier.dart';
import '../page/playlist/playlist_models.dart';
import '../services/notification_service.dart';

/// 弹出「添加到歌单」对话框。
///
/// 只列出手动歌单（排除文件夹歌单与收藏歌单），支持勾选/取消勾选，
/// 以及底部新建歌单。点「确定」时才真正落盘，取消/点窗外丢弃全部临时状态。
Future<void> showAddToPlaylistDialog(
  BuildContext context,
  String songFilePath,
) {
  return showDialog<void>(
    context: context,
    builder: (context) => AddToPlaylistDialog(songFilePath: songFilePath),
  );
}

class AddToPlaylistDialog extends StatefulWidget {
  final String songFilePath;

  const AddToPlaylistDialog({super.key, required this.songFilePath});

  @override
  State<AddToPlaylistDialog> createState() => _AddToPlaylistDialogState();
}

class _AddToPlaylistDialogState extends State<AddToPlaylistDialog> {
  late final PlaylistContentNotifier _notifier;

  /// 手动歌单（isFolderBased == false && isDefault == false）。
  late final List<Playlist> _playlists;

  /// 打开时快照：当前歌曲所属的手动歌单 id。
  late final Set<String> _initialCheckedIds;

  /// 最终勾选状态（已存在歌单 id）。
  late Set<String> _checkedIds;

  /// 新建歌单名（临时，按顺序）。
  final List<String> _newNames = [];

  /// 新建歌单中默认勾选的名字。
  final Set<String> _checkedNewNames = {};

  final TextEditingController _newController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _creating = false;
  String? _newNameError;

  @override
  void initState() {
    super.initState();
    _notifier = context.read<PlaylistContentNotifier>();

    final key = p.normalize(widget.songFilePath).toLowerCase();
    _playlists = _notifier.playlists
        .where((pl) => !pl.isFolderBased && !pl.isDefault)
        .toList();

    _initialCheckedIds = <String>{};
    for (final pl in _playlists) {
      final contains = pl.songFilePaths.any(
        (fp) => p.normalize(fp).toLowerCase() == key,
      );
      if (contains) _initialCheckedIds.add(pl.id);
    }
    _checkedIds = Set<String>.of(_initialCheckedIds);
  }

  @override
  void dispose() {
    _newController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _startCreating() {
    setState(() {
      _creating = true;
      _newNameError = null;
    });
  }

  void _submitNewName() {
    final raw = _newController.text.trim();
    if (raw.isEmpty) {
      setState(() => _newNameError = '歌单名不能为空');
      return;
    }
    final exists = _notifier.playlists.any((pl) => pl.name == raw) ||
        _newNames.contains(raw);
    if (exists) {
      setState(() => _newNameError = '歌单已存在');
      return;
    }
    setState(() {
      _newNames.add(raw);
      _checkedNewNames.add(raw);
      _newController.clear();
      _newNameError = null;
      _creating = false;
    });
  }

  Future<void> _confirm() async {
    bool anyFailed = false;
    try {
      // 1. 先创建所有勾选的新建歌单，并对成功的歌单加入当前歌曲
      for (final name in List<String>.from(_newNames)) {
        final id = await _notifier.createPlaylistSilently(name);
        if (id == null) {
          anyFailed = true;
          continue;
        }
        if (_checkedNewNames.contains(name)) {
          await _notifier.addSongsToPlaylistById(id, [widget.songFilePath]);
        }
      }

      // 2. 对比快照与最终勾选状态，处理已存在歌单的差异
      for (final id in _initialCheckedIds) {
        if (!_checkedIds.contains(id)) {
          await _notifier.removeSongFromPlaylistById(id, widget.songFilePath);
        }
      }
      for (final id in _checkedIds) {
        if (!_initialCheckedIds.contains(id)) {
          await _notifier.addSongsToPlaylistById(id, [widget.songFilePath]);
        }
      }
    } catch (_) {
      anyFailed = true;
    }

    if (!mounted) return;
    if (anyFailed) {
      context.read<NotificationService>().error('部分操作失败');
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.6;
    final totalItems = _playlists.length + _newNames.length;

    return AlertDialog(
      title: const Text('添加到歌单'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: totalItems == 0
                  ? const SizedBox(
                      height: 80,
                      child: Center(child: Text('还没有歌单')),
                    )
                  : Scrollbar(
                      controller: _scrollController,
                      child: ListView.builder(
                        shrinkWrap: true,
                        controller: _scrollController,
                        itemCount: totalItems,
                        itemBuilder: (context, index) {
                          if (index < _playlists.length) {
                            final pl = _playlists[index];
                            return CheckboxListTile(
                              value: _checkedIds.contains(pl.id),
                              onChanged: (v) {
                                setState(() {
                                  if (v == true) {
                                    _checkedIds.add(pl.id);
                                  } else {
                                    _checkedIds.remove(pl.id);
                                  }
                                });
                              },
                              title: Text(pl.name),
                            );
                          }
                          final name = _newNames[index - _playlists.length];
                          return CheckboxListTile(
                            value: _checkedNewNames.contains(name),
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  _checkedNewNames.add(name);
                                } else {
                                  _checkedNewNames.remove(name);
                                }
                              });
                            },
                            title: Text(name),
                            secondary: IconButton(
                              icon: Icon(
                                Icons.close,
                                size: 20,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () {
                                setState(() {
                                  _newNames.remove(name);
                                  _checkedNewNames.remove(name);
                                });
                              },
                            ),
                          );
                        },
                      ),
                    ),
            ),
            const Divider(height: 1),
            // 底部固定「新建歌单」入口 / 内联输入框
            if (!_creating)
              ListTile(
                dense: true,
                leading: Icon(Icons.add, color: colorScheme.primary),
                title: Text(
                  '新建歌单',
                  style: TextStyle(color: colorScheme.primary),
                ),
                onTap: _startCreating,
              )
            else
              ListTile(
                dense: true,
                leading: const Icon(Icons.add),
                title: TextField(
                  controller: _newController,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: '歌单名',
                    isDense: true,
                    errorText: _newNameError,
                  ),
                  onSubmitted: (_) => _submitNewName(),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.check),
                  onPressed: _submitNewName,
                  tooltip: '确认',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('确定'),
        ),
      ],
    );
  }
}
