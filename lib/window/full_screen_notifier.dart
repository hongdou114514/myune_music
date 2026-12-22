import 'package:flutter/foundation.dart';
import 'app_window.dart';

/// 全屏状态的通知源。
/// 状态本身仍以原生窗口为准，此类只负责在状态变化时广播。
class FullScreenNotifier extends ChangeNotifier {
  bool get isFullScreen => AppWindow.instance?.isFullScreen ?? false;

  /// 由窗口事件回调调用
  void notifyChanged() => notifyListeners();

  /// 统一的全屏切换入口
  void toggle() {
    final window = AppWindow.instance;
    if (window == null) return;
    window.isFullScreen = !window.isFullScreen;
    notifyListeners();
  }

  /// 统一的退出全屏入口
  void exit() {
    final window = AppWindow.instance;
    if (window == null) return;
    if (!window.isFullScreen) return;
    window.isFullScreen = false;
    notifyListeners();
  }
}
