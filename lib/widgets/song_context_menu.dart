import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout/navigation_notifier.dart';
import '../page/playlist/playlist_content_notifier.dart';
import '../page/playlist/playlist_models.dart';
import '../page/setting/settings_provider.dart';
import '../services/notification_service.dart';

/// 弹出歌曲右键菜单。
///
/// [showRemoveAction] 为 true 时，在非文件夹歌单下显示「移除歌曲」按钮；
/// [onRemove] 为点击「移除歌曲」后的回调，不显示移除项时传 null。
Future<void> showSongContextMenu(
  BuildContext context, {
  required Offset position,
  required Song song,
  required bool showRemoveAction,
  required VoidCallback? onRemove,
}) async {
  final notifier = context.read<PlaylistContentNotifier>();
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final colorScheme = Theme.of(context).colorScheme;
  final iconColor = colorScheme.primary.withValues(alpha: 0.8);

  final isFolderBasedPlaylist =
      notifier.playlists.isNotEmpty &&
          notifier.selectedIndex >= 0 &&
          notifier.selectedIndex < notifier.playlists.length
      ? notifier.playlists[notifier.selectedIndex].isFolderBased
      : false;

  final individualArtists = notifier.getIndividualArtists(song.artist);

  final result = await showMenu<String>(
    context: context,
    elevation: 6,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      overlay.size.width - position.dx,
      overlay.size.height - position.dy,
    ),
    items: <PopupMenuEntry<String>>[
      PopupMenuItem<String>(
        enabled: false,
        padding: EdgeInsets.zero,
        height: 48,
        child: Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(12),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // IconButton(
              //   tooltip: '置于顶部',
              //   icon: Icon(Icons.arrow_circle_up_rounded, color: iconColor),
              //   onPressed: () => Navigator.pop(context, 'moveToTop'),
              // ),
              IconButton(
                tooltip: '添加到播放队列',
                style: IconButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                icon: const Icon(Icons.playlist_add_circle_outlined),
                onPressed: () => Navigator.pop(context, 'addToQueue'),
              ),
              IconButton(
                tooltip: '作为下一首播放',
                style: IconButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                icon: const Icon(Icons.play_circle_outline_outlined),
                onPressed: () => Navigator.pop(context, 'nextSong'),
              ),
              IconButton(
                tooltip: '显示文件',
                style: IconButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                icon: const Icon(Icons.folder_outlined),
                onPressed: () => Navigator.pop(context, 'showInExplorer'),
              ),
              // 添加到歌单按钮
              IconButton(
                tooltip: '添加到歌单',
                style: IconButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                icon: const Icon(Icons.playlist_add),
                onPressed: () => Navigator.pop(context, 'addToPlaylist'),
              ),
              if (showRemoveAction && !isFolderBasedPlaylist)
                IconButton(
                  tooltip: '移除歌曲',
                  style: IconButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline_outlined),
                  onPressed: () => Navigator.pop(context, 'deleteSong'),
                ),
            ],
          ),
        ),
      ),

      PopupMenuItem<String>(
        value: 'goToSongDetails',
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 20, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '查看歌曲详情',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
              ),
            ),
          ],
        ),
      ),

      PopupMenuItem<String>(
        value: 'goToAlbum',
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(Icons.album_outlined, size: 20, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '转到专辑: ${song.album}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
              ),
            ),
          ],
        ),
      ),

      if (individualArtists.length == 1)
        PopupMenuItem<String>(
          value: 'goToArtist_${individualArtists[0]}',
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '转到歌手: ${individualArtists[0]}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        )
      else
        PopupMenuItem<String>(
          enabled: false,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Icon(Icons.person_outline, size: 20, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: individualArtists
                      .map(
                        (artist) => InkWell(
                          borderRadius: BorderRadius.circular(16),
                          mouseCursor: SystemMouseCursors.click,
                          onTap: () =>
                              Navigator.pop(context, 'goToArtist_$artist'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.4,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                            ),
                            child: Text(
                              artist,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  if (!context.mounted || result == null) return;

  if (result == 'addToQueue') {
    // 添加到播放队列
    await notifier.addToPlayingQueue(song);
  } else if (result == 'nextSong') {
    // 作为下一首播放
    await notifier.addToPlayingQueueNext(song);
  } else if (result == 'deleteSong') {
    onRemove?.call();
  } else if (result == 'showInExplorer') {
    try {
      final directory = File(song.filePath).parent.path;

      if (Platform.isWindows) {
        await Process.run('explorer', ['/select,', song.filePath]);
      } else if (Platform.isMacOS) {
        // 对于MacOS的支持
        await Process.run('open', ['-R', song.filePath]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [directory]);
      }
    } catch (e) {
      if (context.mounted) {
        context.read<NotificationService>().error('打开文件位置失败');
      }
    }
  } else if (result == 'goToSongDetails') {
    final settings = context.read<SettingsProvider>();
    if (settings.hiddenPages.contains('歌曲详情信息')) {
      context.read<NotificationService>().info('歌曲详情页已被隐藏，无法跳转');
      return;
    }
    notifier.setViewingSong(song);
    if (context.mounted) {
      context.read<NavigationNotifier>().pushRoute('/song_details');
    }
  } else if (result == 'goToAlbum') {
    final settings = context.read<SettingsProvider>();
    if (settings.hiddenPages.contains('专辑')) {
      context.read<NotificationService>().info('专辑页已被隐藏，无法跳转');
      return;
    }
    notifier.setActiveAlbumView(song.album);
    if (context.mounted) {
      context.read<NavigationNotifier>().pushRoute('/albums');
    }
  } else if (result.startsWith('goToArtist_')) {
    final settings = context.read<SettingsProvider>();
    if (settings.hiddenPages.contains('歌手')) {
      context.read<NotificationService>().info('歌手页已被隐藏，无法跳转');
      return;
    }
    final artist = result.substring('goToArtist_'.length);
    notifier.setActiveArtistView(artist);
    if (context.mounted) {
      context.read<NavigationNotifier>().pushRoute('/artists');
    }
    // 添加到歌单：弹出歌单选择对话框，用户选择目标歌单后调用 addSongsToPlaylistById
  } else if (result == 'addToPlaylist') {
    _showSelectPlaylistDialog(context, notifier, [song.filePath]);
  }
}

/// 弹出歌单选择对话框，将指定歌曲路径添加到用户选择的歌单中。
///
/// [songPaths] 是要添加的歌曲文件路径列表，支持单曲或多曲。
/// 会排除当前所在歌单和基于文件夹的歌单
void _showSelectPlaylistDialog(
  BuildContext context,
  PlaylistContentNotifier notifier,
  List<String> songPaths,
) {
  showDialog(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: const Text('添加到歌单'),
        content: Selector<PlaylistContentNotifier, List<Playlist>>(
          selector: (context, notifier) => notifier.playlists,
          builder: (context, playlists, _) {
            final scrollController = ScrollController();
            final currentPlaylistIndex = notifier.selectedIndex;
            final currentPlaylist = currentPlaylistIndex >= 0
                ? playlists[currentPlaylistIndex]
                : null;

            // 过滤出可选的目标歌单：排除当前歌单和文件夹歌单
            final targetPlaylists = playlists.where((playlist) {
              return playlist != currentPlaylist && !playlist.isFolderBased;
            }).toList();

            if (targetPlaylists.isEmpty) {
              return const Text('没有可添加的歌单');
            }

            return Container(
              width: 300,
              constraints: const BoxConstraints(maxHeight: 300),
              child: Scrollbar(
                controller: scrollController,
                child: ListView.builder(
                  shrinkWrap: true,
                  controller: scrollController,
                  itemCount: targetPlaylists.length,
                  itemBuilder: (context, index) {
                    final playlist = targetPlaylists[index];
                    return ListTile(
                      title: Text(playlist.name),
                      onTap: () async {
                        // 调用 API 添加歌曲到目标歌单，返回实际新增数量
                        final addedCount = await notifier
                            .addSongsToPlaylistById(playlist.id, songPaths);
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                          // 根据返回值给出不同提示
                          if (addedCount > 0) {
                            dialogContext.read<NotificationService>().info(
                              '已添加到歌单「${playlist.name}」',
                            );
                          } else {
                            dialogContext.read<NotificationService>().info(
                              '歌曲已存在于歌单「${playlist.name}」',
                            );
                          }
                        }
                      },
                    );
                  },
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
}
