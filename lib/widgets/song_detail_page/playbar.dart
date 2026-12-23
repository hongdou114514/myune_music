import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:provider/provider.dart';
import 'package:rxdart/rxdart.dart';
import '../../page/playlist/playlist_content_notifier.dart';
import '../volume_control_state.dart';
import '../add_to_playlist_dialog.dart';
import '../balance_rate_control.dart';
import '../play_pause_button.dart';
import '../play_mode_button.dart';

// 格式化时间函数
String _formatDuration(Duration duration) {
  if (duration == Duration.zero) return '00:00';
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  final seconds = twoDigits(duration.inSeconds.remainder(60));
  return "$minutes:$seconds";
}

class Playbar extends StatefulWidget {
  final bool isLandscape;
  const Playbar({super.key, this.isLandscape = false});

  @override
  State<Playbar> createState() => _PlaybarState();
}

class _PlaybarState extends State<Playbar> {
  double _currentSliderValue = 0.0;
  bool _isDraggingSlider = false; // 判断用户是否正在拖动滑块
  int _dragSessionId = 0;
  Player? _boundPlayer;
  Stream<Duration?>? _throttledPositionStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<PlaylistContentNotifier>().mediaPlayer;
    if (!identical(_boundPlayer, player)) {
      _boundPlayer = player;
      _throttledPositionStream = player.stream.position
          .throttleTime(const Duration(milliseconds: 200))
          .asBroadcastStream();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Color onBarColor = colorScheme.onSurface;
    final Color accentColor = colorScheme.primary;
    final playlistNotifier = context.read<PlaylistContentNotifier>();
    final Player player = playlistNotifier.mediaPlayer;
    final Stream<Duration?> positionStream =
        _throttledPositionStream ??
        player.stream.position.throttleTime(const Duration(milliseconds: 200));

    final size = MediaQuery.sizeOf(context);
    final double width = size.width > 0 ? size.width : 1150.0;
    final double height = size.height > 0 ? size.height : 620.0;
    final double scale = (math.sqrt(
      (width * height) / (1150.0 * 620.0),
    )).clamp(0.75, 2.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 播放时间显示
        StreamBuilder<Duration?>(
          stream: positionStream, // 复用节流后的位置流
          initialData: playlistNotifier.currentPosition, // 使用 Notifier 中的同步数据
          builder: (context, positionSnapshot) {
            final currentPosition = positionSnapshot.data ?? Duration.zero;
            return StreamBuilder<Duration?>(
              stream: player.stream.duration, // 监听总时长
              initialData: playlistNotifier.totalDuration, // 使用 Notifier 中的同步数据
              builder: (context, totalDurationSnapshot) {
                final totalDuration =
                    totalDurationSnapshot.data ?? Duration.zero;
                return RepaintBoundary(
                  child: Text(
                    '${_formatDuration(currentPosition)} / ${_formatDuration(totalDuration)}',
                    style: TextStyle(
                      color: onBarColor.withValues(alpha: 0.7),
                      fontSize: 12 * scale,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            );
          },
        ),
        SizedBox(height: 8 * scale),
        // 进度条
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2.0 * scale,
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6.0 * scale),
            overlayShape: SliderComponentShape.noOverlay,
            activeTrackColor: accentColor,
            inactiveTrackColor: onBarColor.withValues(alpha: 0.7),
            thumbColor: accentColor,
            showValueIndicator: ShowValueIndicator.onDrag,
          ),
          child: StreamBuilder<Duration?>(
            stream: positionStream,
            initialData: player.state.position,
            builder: (context, snapshot) {
              final currentPosition = snapshot.data ?? Duration.zero;
              final totalDuration = player.state.duration;
              double sliderValue = 0.0;

              if (_isDraggingSlider) {
                sliderValue = _currentSliderValue;
              } else {
                sliderValue = totalDuration.inMilliseconds == 0
                    ? 0.0
                    : currentPosition.inMilliseconds /
                          totalDuration.inMilliseconds;
              }

              return Slider(
                value: sliderValue.clamp(0.0, 1.0),
                min: 0.0,
                max: 1.0,
                label: _isDraggingSlider
                    ? _formatDuration(
                        Duration(
                          milliseconds:
                              (player.state.duration.inMilliseconds *
                                      sliderValue)
                                  .round(),
                        ),
                      )
                    : null,
                onChanged: (double newValue) {
                  setState(() {
                    _isDraggingSlider = true;
                    _currentSliderValue = newValue;
                  });
                },
                onChangeStart: (double startValue) {
                  _dragSessionId++;
                  _isDraggingSlider = true; // 开始拖动
                },
                onChangeEnd: (double endValue) async {
                  final currentSessionId = _dragSessionId;
                  final totalDuration = player.state.duration;
                  final seekPosition = Duration(
                    milliseconds: (totalDuration.inMilliseconds * endValue)
                        .round(),
                  );
                  player.seek(seekPosition); // 拖动结束后才实际 seek
                  await Future.delayed(const Duration(milliseconds: 200));
                  if (mounted && _dragSessionId == currentSessionId) {
                    setState(() {
                      _isDraggingSlider = false; // 结束拖动
                      _currentSliderValue = totalDuration.inMilliseconds == 0
                          ? 0.0
                          : seekPosition.inMilliseconds /
                                totalDuration.inMilliseconds;
                    });
                  }
                },
              );
            },
          ),
        ),
        SizedBox(height: 4 * scale),
        // 播放控制按钮
        LayoutBuilder(
          builder: (context, constraints) {
            final double a = constraints.maxWidth / 2;
            // 两排（每排 3 个）条件：横屏且右侧可用宽度不足
            final bool twoRows = widget.isLandscape && a < 219;
            // 右侧六个按钮（仅定义一次，供一排/两排共用）
            final Widget favoriteBtn = Selector<PlaylistContentNotifier, bool>(
              selector: (_, n) => n.isCurrentSongFavorite,
              builder: (context, isFav, _) {
                final hasSong = context.select<PlaylistContentNotifier, bool>(
                  (n) => n.currentSong != null,
                );
                return IconButton(
                  iconSize: 24 * scale,
                  icon: Icon(
                    isFav ? Icons.favorite : Icons.favorite_border,
                    color: isFav
                        ? const Color(0xFFE57373)
                        : onBarColor.withValues(alpha: 0.7),
                  ),
                  onPressed: hasSong
                      ? () => playlistNotifier.toggleFavoriteCurrentSong()
                      : null,
                  tooltip: isFav ? '取消收藏' : '收藏',
                );
              },
            );
            final Widget addToPlaylistBtn =
                Selector<PlaylistContentNotifier, bool>(
                  selector: (_, n) => n.currentSong != null,
                  builder: (context, hasSong, _) {
                    return IconButton(
                      iconSize: 24 * scale,
                      icon: Icon(
                        Icons.playlist_add,
                        color: onBarColor.withValues(alpha: 0.7),
                      ),
                      tooltip: '添加到歌单',
                      onPressed: hasSong
                          ? () {
                              final song = context
                                  .read<PlaylistContentNotifier>()
                                  .currentSong;
                              if (song != null) {
                                showAddToPlaylistDialog(context, song.filePath);
                              }
                            }
                          : null,
                    );
                  },
                );
            final Widget playModeBtn =
                Selector<PlaylistContentNotifier, PlayMode>(
                  selector: (_, notifier) => notifier.playMode,
                  builder: (context, playMode, _) {
                    return PlayModeButton(
                      playMode: playMode,
                      color: onBarColor.withValues(alpha: 0.7),
                      activeColor: accentColor,
                      size: 24.0 * scale,
                      onPressed: playlistNotifier.togglePlayMode,
                    );
                  },
                );
            final Widget volumeBtn = VolumeControl(
              player: player,
              iconColor: onBarColor,
              size: 24.0 * scale,
            );
            final Widget balanceBtn = BalanceRateControl(
              player: player,
              iconColor: onBarColor,
              size: 24.0 * scale,
            );
            final Widget playlistBtn = IconButton(
              icon: Icon(
                Icons.lyrics_outlined,
                color: onBarColor.withValues(alpha: 0.7),
              ),
              iconSize: 23 * scale,
              tooltip: '播放列表',
              onPressed: () {
                // 打开右侧抽屉
                Scaffold.of(context).openEndDrawer();
              },
            );
            return Row(
              mainAxisAlignment:
                  MainAxisAlignment.spaceBetween, // 使左右两边的内容分别对齐到两端
              children: [
                // 左侧
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.5,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min, // 确保这个Row只占用必要的空间
                      children: [
                        // 上一首
                        IconButton(
                          icon: Icon(
                            Icons.skip_previous,
                            color: onBarColor,
                            size: 28 * scale,
                          ),
                          onPressed: () => playlistNotifier.playPrevious(),
                        ),
                        // 播放/暂停按钮
                        StreamBuilder<bool>(
                          stream: player.stream.playing,
                          initialData: playlistNotifier.isPlaying,
                          builder: (context, snapshot) {
                            final isPlaying = snapshot.data ?? false;
                            return PlayPauseButton(
                              isPlaying: isPlaying,
                              color: accentColor,
                              size: 36.0 * scale,
                              onPressed: isPlaying
                                  ? playlistNotifier.pause
                                  : playlistNotifier.play,
                            );
                          },
                        ),
                        // 下一首
                        IconButton(
                          icon: Icon(
                            Icons.skip_next,
                            color: onBarColor,
                            size: 28 * scale,
                          ),
                          onPressed: () => playlistNotifier.playNext(),
                        ),
                      ],
                    ),
                  ),
                ),
                // 右侧
                Expanded(
                  child: LayoutBuilder(
                    builder: (ctx, c) {
                      final double natural = twoRows ? 144.0 : 288.0;
                      final double rawFactor = (c.maxWidth / natural).clamp(
                        0.0,
                        1.0,
                      );
                      final double dpr = MediaQuery.devicePixelRatioOf(ctx);
                      // 右组图标未缩放时的基准边长（播放列表 23*scale 更小，取最大的 24*scale）
                      final double iconBase = 24 * scale;
                      final double iconBasePhys = iconBase * dpr;
                      // 量化到整数物理像素以复用字形栅格化缓存；
                      // round 向上取整时会被 min 压回 rawFactor，退化为连续缩放，
                      // 从而把边界跳变上限从 1px 降到 0.5px。
                      final double snappedPhys = (iconBasePhys * rawFactor)
                          .roundToDouble();
                      final double factor = rawFactor >= 1.0
                          ? 1.0
                          : math.max(
                              0.005,
                              math.min(snappedPhys / iconBasePhys, rawFactor),
                            );
                      // 右组自然高：单个按钮边长取 48 与 iconBase+16 的较大值
                      final double itemSide = math.max(48.0, iconBase + 16.0);
                      final double naturalHeight = twoRows
                          ? itemSide * 2
                          : itemSide;
                      return Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: natural * factor,
                          height: naturalHeight * factor,
                          // 松约束：右组子项必须全为固定尺寸，不得引入 Expanded/Flexible，
                          // 否则布局行为与预期不符且不会报 RenderFlex overflow。
                          child: OverflowBox(
                            alignment: Alignment.centerRight,
                            minWidth: 0,
                            maxWidth: double.infinity,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: Transform.scale(
                              scale: factor,
                              alignment: Alignment.centerRight,
                              child: twoRows
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            favoriteBtn,
                                            addToPlaylistBtn,
                                            playModeBtn,
                                          ],
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            volumeBtn,
                                            balanceBtn,
                                            playlistBtn,
                                          ],
                                        ),
                                      ],
                                    )
                                  : Row(
                                      mainAxisSize:
                                          MainAxisSize.min, // 确保这个Row只占用必要的空间
                                      children: [
                                        favoriteBtn,
                                        addToPlaylistBtn,
                                        playModeBtn,
                                        volumeBtn,
                                        balanceBtn,
                                        playlistBtn,
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

// 竖屏模式下的底部播放控制栏
class PortraitPlaybar extends StatefulWidget {
  const PortraitPlaybar({super.key});

  @override
  State<PortraitPlaybar> createState() => _PortraitPlaybarState();
}

class _PortraitPlaybarState extends State<PortraitPlaybar> {
  double _currentSliderValue = 0.0;
  bool _isDraggingSlider = false; // 判断用户是否正在拖动滑块
  int _dragSessionId = 0;
  Player? _boundPlayer;
  Stream<Duration?>? _throttledPositionStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<PlaylistContentNotifier>().mediaPlayer;
    if (!identical(_boundPlayer, player)) {
      _boundPlayer = player;
      _throttledPositionStream = player.stream.position
          .throttleTime(const Duration(milliseconds: 200))
          .asBroadcastStream();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Color onBarColor = colorScheme.onSurface;
    final Color accentColor = colorScheme.primary;
    final playlistNotifier = context.read<PlaylistContentNotifier>();
    final Player player = playlistNotifier.mediaPlayer;
    final Stream<Duration?> positionStream =
        _throttledPositionStream ??
        player.stream.position.throttleTime(const Duration(milliseconds: 200));

    final size = MediaQuery.sizeOf(context);
    final double width = size.width > 0 ? size.width : 1150.0;
    final double height = size.height > 0 ? size.height : 620.0;
    final double scale = (math.sqrt(
      (width * height) / (1150.0 * 620.0),
    )).clamp(0.5, 2.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 播放时间显示
          StreamBuilder<Duration?>(
            stream: positionStream, // 复用节流后的位置流
            initialData: playlistNotifier.currentPosition, // 使用 Notifier 中的同步数据
            builder: (contextEntertainment, positionSnapshot) {
              final currentPosition = positionSnapshot.data ?? Duration.zero;
              return StreamBuilder<Duration?>(
                stream: player.stream.duration, // 监听总时长
                initialData:
                    playlistNotifier.totalDuration, // 使用 Notifier 中的同步数据
                builder: (context, totalDurationSnapshot) {
                  final totalDuration =
                      totalDurationSnapshot.data ?? Duration.zero;
                  return RepaintBoundary(
                    child: Text(
                      '${_formatDuration(currentPosition)} / ${_formatDuration(totalDuration)}',
                      style: TextStyle(
                        color: onBarColor.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          SizedBox(height: 8 * scale),
          // 进度条
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.0,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.0),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: accentColor,
              inactiveTrackColor: onBarColor.withValues(alpha: 0.7),
              thumbColor: accentColor,
              showValueIndicator: ShowValueIndicator.onDrag,
            ),
            child: StreamBuilder<Duration?>(
              stream: positionStream,
              initialData: player.state.position,
              builder: (context, snapshot) {
                final currentPosition = snapshot.data ?? Duration.zero;
                final totalDuration = player.state.duration;
                double sliderValue = 0.0;

                if (_isDraggingSlider) {
                  sliderValue = _currentSliderValue;
                } else {
                  sliderValue = totalDuration.inMilliseconds == 0
                      ? 0.0
                      : currentPosition.inMilliseconds /
                            totalDuration.inMilliseconds;
                }

                return Slider(
                  value: sliderValue.clamp(0.0, 1.0),
                  min: 0.0,
                  max: 1.0,
                  label: _isDraggingSlider
                      ? _formatDuration(
                          Duration(
                            milliseconds:
                                (player.state.duration.inMilliseconds *
                                        sliderValue)
                                    .round(),
                          ),
                        )
                      : null,
                  onChanged: (double newValue) {
                    setState(() {
                      _isDraggingSlider = true;
                      _currentSliderValue = newValue;
                    });
                  },
                  onChangeStart: (double startValue) {
                    _dragSessionId++;
                    _isDraggingSlider = true; // 开始拖动
                  },
                  onChangeEnd: (double endValue) async {
                    final currentSessionId = _dragSessionId;
                    final totalDuration = player.state.duration;
                    final seekPosition = Duration(
                      milliseconds: (totalDuration.inMilliseconds * endValue)
                          .round(),
                    );
                    player.seek(seekPosition); // 拖动结束后才实际 seek
                    await Future.delayed(const Duration(milliseconds: 200));
                    if (mounted && _dragSessionId == currentSessionId) {
                      setState(() {
                        _isDraggingSlider = false; // 结束拖动
                        _currentSliderValue = totalDuration.inMilliseconds == 0
                            ? 0.0
                            : seekPosition.inMilliseconds /
                                  totalDuration.inMilliseconds;
                      });
                    }
                  },
                );
              },
            ),
          ),
          SizedBox(height: 4 * scale),
          Row(
            children: [
              // 左侧组：上一首 / 播放暂停 / 下一首
              IconButton(
                icon: Icon(Icons.skip_previous, color: onBarColor, size: 28),
                onPressed: () => playlistNotifier.playPrevious(),
              ),
              SizedBox(width: 16 * scale),
              // 播放/暂停
              StreamBuilder<bool>(
                stream: player.stream.playing,
                initialData: playlistNotifier.isPlaying,
                builder: (context, snapshot) {
                  final isPlaying = snapshot.data ?? false;
                  return PlayPauseButton(
                    isPlaying: isPlaying,
                    color: accentColor,
                    size: 36,
                    onPressed: isPlaying
                        ? playlistNotifier.pause
                        : playlistNotifier.play,
                  );
                },
              ),
              SizedBox(width: 16 * scale),
              // 下一首
              IconButton(
                icon: Icon(Icons.skip_next, color: onBarColor, size: 28),
                onPressed: () => playlistNotifier.playNext(),
              ),
              // 中间弹性空隙：两组分别贴近左右两端
              const Spacer(),
              // 右侧组：收藏 / 播放模式
              // 收藏 / 取消收藏当前播放歌曲
              Selector<PlaylistContentNotifier, bool>(
                selector: (_, n) => n.isCurrentSongFavorite,
                builder: (context, isFav, _) {
                  final hasSong = context.select<PlaylistContentNotifier, bool>(
                    (n) => n.currentSong != null,
                  );
                  return IconButton(
                    iconSize: 24,
                    icon: Icon(
                      isFav ? Icons.favorite : Icons.favorite_border,
                      color: isFav
                          ? const Color(0xFFE57373)
                          : onBarColor.withValues(alpha: 0.7),
                    ),
                    onPressed: hasSong
                        ? () => playlistNotifier.toggleFavoriteCurrentSong()
                        : null,
                    tooltip: isFav ? '取消收藏' : '收藏',
                  );
                },
              ),
              SizedBox(width: 16 * scale),
              // 添加到歌单
              Selector<PlaylistContentNotifier, bool>(
                selector: (_, n) => n.currentSong != null,
                builder: (context, hasSong, _) {
                  return IconButton(
                    iconSize: 24,
                    icon: Icon(
                      Icons.playlist_add,
                      color: onBarColor.withValues(alpha: 0.7),
                    ),
                    tooltip: '添加到歌单',
                    onPressed: hasSong
                        ? () {
                            final song = context
                                .read<PlaylistContentNotifier>()
                                .currentSong;
                            if (song != null) {
                              showAddToPlaylistDialog(context, song.filePath);
                            }
                          }
                        : null,
                  );
                },
              ),
              SizedBox(width: 16 * scale),
              // 播放模式
              Selector<PlaylistContentNotifier, PlayMode>(
                selector: (_, notifier) => notifier.playMode,
                builder: (context, playMode, _) {
                  return PlayModeButton(
                    playMode: playMode,
                    color: onBarColor.withValues(alpha: 0.7),
                    activeColor: accentColor,
                    size: 24.0,
                    onPressed: playlistNotifier.togglePlayMode,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
