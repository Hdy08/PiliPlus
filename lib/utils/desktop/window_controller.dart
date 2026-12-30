import 'dart:async' show Timer;
import 'dart:io' show Platform;

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/desktop/tray_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:nativeapi/nativeapi.dart';

class WindowController {
  WindowController._();
  static WindowController get instance => _instance;
  static final WindowController _instance = WindowController._();

  int? _windowId;
  Window? _window;
  Window? get window => _window;

  double? _opacity;

  final _setting = GStorage.setting;
  Timer? _boundsTimer;
  static const _kDuration = Duration(milliseconds: 200);

  late bool minimizeOnExit = Pref.minimizeOnExit;
  late bool pauseOnMinimize = Pref.pauseOnMinimize;
  late bool isPlaying = false;

  void init() {
    assert(_window == null);

    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    _window = window;
    _windowId = window.addListener(_windowListener);
  }

  void _windowListener(WindowEvent event) {
    switch (event) {
      case WindowFocusedEvent():
        // https://github.com/leanflutter/window_manager/issues/571
        _setOpacityOnWindows(1.0);
        break;
      case WindowBlurredEvent():
        break;
      case WindowMinimizedEvent():
        break;
      case WindowMaximizedEvent() || WindowRestoredEvent():
        _saveMaximizedState();
        break;
      case WindowMovedEvent() || WindowResizedEvent():
        _boundsTimer?.cancel();
        _boundsTimer = Timer(_kDuration, _saveNormalBounds);
        break;
      case WindowCreatedEvent():
        break;
      case WindowClosedEvent():
        break;
      case WindowEnteredFullScreenEvent():
        break;
      case WindowExitedFullScreenEvent():
        break;
      case WindowCloseRequestedEvent():
        event.request.cancel();
        if (TrayController.instance.showTrayIcon && minimizeOnExit) {
          _hide();
        } else {
          onClose();
        }
        break;
      case WindowPropertyChangedEvent():
        break;
      case WindowOcclusionChangedEvent():
        break;
      case WindowDockedEvent():
        break;
      case WindowUndockedEvent():
        break;
      case WindowScaleFactorChangedEvent():
        break;
      case WindowDismissRequestedEvent():
        break;
      case WindowModifiersChangedEvent():
        break;
    }
  }

  Future<void>? _saveMaximizedState() {
    final window = _window;
    if (window == null ||
        window.isMinimized ||
        window.isFullScreen ||
        (PlPlayerController.instance?.isDesktopPip ?? false)) {
      return null;
    }
    final maximized = window.isMaximized;
    if (maximized == Pref.isWindowMaximized) return null;
    return _setting.put(SettingBoxKey.isWindowMaximized, maximized);
  }

  Future<void>? _saveNormalBounds() {
    final window = _window;
    if (window == null || window.isMinimized) return null;
    if (PlPlayerController.instance?.updatePipBounds(window) ?? false) {
      return null;
    }
    if (window.isMaximized || window.isFullScreen) return null;
    final bounds = window.bounds;
    return _setting.putAll({
      SettingBoxKey.windowSize: [bounds.width, bounds.height],
      SettingBoxKey.windowPosition: [bounds.x, bounds.y],
    });
  }

  void _playIfNeeded() {
    if (pauseOnMinimize && isPlaying) {
      PlPlayerController.instance?.play();
    }
  }

  void _pauseIfNeeded() {
    if (pauseOnMinimize) {
      if (PlPlayerController.instance case final player?) {
        if (isPlaying = player.playerStatus.isPlaying) {
          player.pause();
        }
      } else {
        isPlaying = false;
      }
    }
  }

  Future<void> onClose() async {
    _boundsTimer?.cancel();
    await Future.wait([?_saveMaximizedState(), ?_saveNormalBounds()]);
    await GStorage.compact();
    await GStorage.close();
    TrayController.instance.dispose();
    DeviceUtils.exitApp();
  }

  void _setOpacityOnWindows(double opacity) {
    if (Platform.isWindows && _opacity != opacity) {
      _opacity = opacity;
      _window?.opacity = opacity;
    }
  }

  void _hide() {
    _pauseIfNeeded();
    // https://github.com/leanflutter/window_manager/issues/571
    _setOpacityOnWindows(0.0);
    _window?.hide();
  }

  void show() {
    _window
      ?..show()
      ..focus();
    _playIfNeeded();
  }

  void toggleVisibility() {
    final window = _window;
    if (window == null) return;
    window.isVisible ? _hide() : show();
  }

  void dispose() {
    _boundsTimer?.cancel();
    _window?.removeListener(_windowId!);
    _window = null;
  }
}
