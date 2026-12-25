import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:silky_scroll/silky_scroll.dart';
import '../theme/scroll_config.dart';

import '../page/playlist/playlist_content_notifier.dart';
import '../page/playlist/playlist_content_widget.dart';
import '../page/playlist/playlist_models.dart';
import '../utils/scroll_to_index.dart';
import 'locate_playing_song_button.dart';

class PlayingQueueDrawer extends StatefulWidget {
  const PlayingQueueDrawer({super.key});

  @override
  State<PlayingQueueDrawer> createState() => PlayingQueueDrawerState();
}

class PlayingQueueDrawerState extends State<PlayingQueueDrawer> {
  late final ScrollController scrollController = ScrollController();
  // 定位到当前播放歌曲后，用于让目标条目闪烁一下
  final LocatePulseNotifier _locatePulse = LocatePulseNotifier();

  // 撤销提示条状态
  Timer? _undoTimer;
  bool _showUndoBar = false;
  Song? _undoSong;
  String? _undoPrevPath;
  String? _undoNextPath;

  @override
  void dispose() {
    _undoTimer?.cancel();
    scrollController.dispose();
    _locatePulse.dispose();
    super.dispose();
  }

  // 把正在播放的歌曲滚动到队列可视区域中部，并触发一次高亮闪烁
  Future<void> _locatePlayingSong(PlaylistContentNotifier notifier) async {
    final index = notifier.currentPlayingQueueIndex;
    if (index < 0) return;

    final song = notifier.currentSong;
    if (song == null) return;

    await scrollToIndexInList(
      controller: scrollController,
      index: index,
      itemCount: notifier.playingQueueSongs.length,
    );

    if (!mounted) return;
    _locatePulse.pulse(song.filePath);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlaylistContentNotifier>(
      builder: (context, notifier, child) {
        // 获取播放队列
        final queue = notifier.playingQueueSongs;
        final playingPlaylist = notifier.playingPlaylist;

        return Drawer(
          width: 400,
          child: Stack(
            children: [
              SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 抽屉的标题栏
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Text(
                            '正在播放 (${queue.length})',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.pause_circle_outline,
                              color: notifier.stopAfterQueue
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).disabledColor,
                            ),
                            onPressed: () {
                              notifier.setStopAfterQueue(
                                !notifier.stopAfterQueue,
                              );
                            },
                            tooltip:
                                '播完当前队列后暂停${notifier.playMode == PlayMode.repeatOne ? '\n(单曲循环模式下只会播放当前歌曲)' : ''}\n${notifier.stopAfterQueue ? '当前: 启用' : '当前: 禁用'}',
                          ),
                          IconButton(
                            icon: const Icon(Icons.playlist_add),
                            onPressed: queue.isNotEmpty
                                ? () => _showSaveQueueAsPlaylistDialog(
                                    context,
                                    notifier,
                                    queue,
                                  )
                                : null,
                            tooltip: '保存当前队列为歌单',
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(context).pop(),
                            tooltip: '关闭',
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // 歌曲列表
                    if (queue.isEmpty)
                      const Expanded(
                        child: Center(child: Text('当前没有播放任何歌曲')),
                      )
                    else
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Padding(
                                // 提示条显示时为底部留出空间，避免遮挡列表末项
                                padding: EdgeInsets.fromLTRB(
                                  8,
                                  0,
                                  8,
                                  _showUndoBar ? 72 : 0,
                                ),

                                child: SilkyScroll(
                                  controller: scrollController,
                                  silkyScrollDuration: ScrollConfig.duration,
                                  scrollSpeed: ScrollConfig.speed,
                                  animationCurve: ScrollConfig.curve,
                                  builder: (context, controller, physics, _) =>
                                      ListView.builder(
                                        controller: controller,
                                        physics: physics,
                                        padding: const EdgeInsets.only(top: 8),
                                        itemExtent: songTileExtentOf(context),
                                        itemCount: queue.length,
                                        itemBuilder: (context, index) {
                                          final song = queue[index];

                                          // 再次复用 SongTileWidget，外层包侧滑删除
                                          return Dismissible(
                                            key: ValueKey(
                                              '${song.filePath}#$index',
                                            ),
                                            direction:
                                                DismissDirection.endToStart,
                                            dismissThresholds: const {
                                              DismissDirection.endToStart: 0.5,
                                            },
                                            background: Container(
                                              alignment: Alignment.centerRight,
                                              padding: const EdgeInsets.only(
                                                right: 24,
                                              ),
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.error,
                                              child: Icon(
                                                Icons.delete,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onError,
                                              ),
                                            ),
                                            onDismissed: (_) {
                                              _handleDismissed(
                                                notifier,
                                                index,
                                                song,
                                              );
                                            },
                                            child: SongTileWidget(
                                              key: ValueKey(song.filePath),
                                              song: song,
                                              index: index,
                                              enableContextMenu: false, // 禁用右键菜单
                                              locatePulse: _locatePulse,
                                              showLeadingIndex: true,
                                              // 传入当前播放的歌单作为上下文
                                              contextPlaylist:
                                                  playingPlaylist ??
                                                  notifier
                                                      .allSongsVirtualPlaylist,
                                              onTap: () {
                                                // 这里的index正好就是歌曲在队列中的索引
                                                notifier.playSongFromQueue(
                                                  index,
                                                );
                                              },
                                            ),
                                          );
                                        },
                                      ),
                                ),
                              ),
                            ),
                            // 队列里有正在播放的歌曲时，提供一键定位
                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: LocatePlayingSongButton(
                                visible: notifier.currentPlayingQueueIndex >= 0,
                                onPressed: () => _locatePlayingSong(notifier),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // 删除后浮出的撤销提示条
              if (_showUndoBar)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(8),
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Text('已从队列移除'),
                          const Spacer(),
                          TextButton(
                            onPressed: () => _handleUndo(notifier),
                            child: const Text('撤销'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // 处理队列项侧滑删除：校验并定位实际下标、记录撤销锚点、弹出撤销提示条
  Future<void> _handleDismissed(
    PlaylistContentNotifier notifier,
    int index,
    Song song,
  ) async {
    final queue = List<Song>.from(notifier.playingQueueSongs);
    // 闭包捕获的 index 可能因队列变化失效，先校验再回退按路径定位
    int targetIndex;
    if (index >= 0 &&
        index < queue.length &&
        queue[index].filePath == song.filePath) {
      targetIndex = index;
    } else {
      targetIndex = queue.indexWhere((s) => s.filePath == song.filePath);
    }
    if (targetIndex < 0 || targetIndex >= queue.length) return;

    final removedSong = queue[targetIndex];
    final prevPath = targetIndex > 0 ? queue[targetIndex - 1].filePath : null;
    final nextPath = targetIndex + 1 < queue.length
        ? queue[targetIndex + 1].filePath
        : null;

    await notifier.removeFromQueueAt(targetIndex);

    if (!mounted) return;
    _undoTimer?.cancel();
    setState(() {
      _undoSong = removedSong;
      _undoPrevPath = prevPath;
      _undoNextPath = nextPath;
      _showUndoBar = true;
    });
    _undoTimer = Timer(const Duration(milliseconds: 4000), () {
      if (!mounted) return;
      setState(() {
        _showUndoBar = false;
        _undoSong = null;
        _undoPrevPath = null;
        _undoNextPath = null;
      });
    });
  }

  // 点击撤销：按删除时记录的锚点（后继/前驱）把歌曲插回原位置
  Future<void> _handleUndo(PlaylistContentNotifier notifier) async {
    final song = _undoSong;
    if (song == null) return;

    final queue = notifier.playingQueueSongs;
    int anchorIndex = 0;

    final nextPath = _undoNextPath;
    final prevPath = _undoPrevPath;
    final nextIndex = nextPath != null
        ? queue.indexWhere((s) => s.filePath == nextPath)
        : -1;
    if (nextIndex >= 0) {
      // 后继存在：插到后继之前
      anchorIndex = nextIndex;
    } else {
      final prevIndex = prevPath != null
          ? queue.indexWhere((s) => s.filePath == prevPath)
          : -1;
      // 前驱存在：插到前驱之后；前后都不存在（队列被删空）：插到 0
      anchorIndex = prevIndex >= 0 ? prevIndex + 1 : 0;
    }

    _undoTimer?.cancel();
    await notifier.insertIntoQueueAt(anchorIndex, song);

    if (!mounted) return;
    setState(() {
      _showUndoBar = false;
      _undoSong = null;
      _undoPrevPath = null;
      _undoNextPath = null;
    });
  }

  void _showSaveQueueAsPlaylistDialog(
    BuildContext context,
    PlaylistContentNotifier notifier,
    List<Song> queue,
  ) {
    final TextEditingController controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('保存当前队列为歌单'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('请输入新歌单的名称：'),
              const SizedBox(height: 8),
              Focus(
                onFocusChange: (hasFocus) {
                  notifier.setDisableHotKeys(hasFocus);
                },
                child: TextField(
                  controller: controller,
                  decoration: const InputDecoration(
                    hintText: '输入歌单名称',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      _saveQueueAsPlaylist(
                        context,
                        notifier,
                        queue,
                        value.trim(),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '将保存 ${queue.length} 首歌曲到新歌单',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () {
                final playlistName = controller.text.trim();
                if (playlistName.isNotEmpty) {
                  _saveQueueAsPlaylist(context, notifier, queue, playlistName);
                }
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
  }

  void _saveQueueAsPlaylist(
    BuildContext context,
    PlaylistContentNotifier notifier,
    List<Song> queue,
    String playlistName,
  ) async {
    final success = await notifier.saveQueueAsPlaylist(playlistName, queue);
    if (success && context.mounted) {
      Navigator.of(context).pop();
    }
  }
}
