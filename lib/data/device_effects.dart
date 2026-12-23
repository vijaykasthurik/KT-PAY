import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Abstraction for device hardware side-effects (wakelock, brightness, chime, haptics).
abstract class DeviceEffects {
  Future<void> enterQrDisplayMode();
  Future<void> exitQrDisplayMode();
  Future<void> playPaymentSuccessFeedback();
}

/// Real Android implementation using wakelock_plus, screen_brightness, audioplayers,
/// and system haptics (only requires INTERNET + VIBRATE permissions).
class RealDeviceEffects implements DeviceEffects {
  bool _inQrMode = false;
  double? _previousBrightness;
  AudioPlayer? _player;

  @override
  Future<void> enterQrDisplayMode() async {
    if (_inQrMode) return;
    _inQrMode = true;
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    try {
      _previousBrightness = await ScreenBrightness.instance.application;
      await ScreenBrightness.instance.setApplicationScreenBrightness(0.95);
    } catch (_) {}
  }

  @override
  Future<void> exitQrDisplayMode() async {
    if (!_inQrMode) return;
    _inQrMode = false;
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    try {
      if (_previousBrightness != null) {
        await ScreenBrightness.instance
            .setApplicationScreenBrightness(_previousBrightness!);
        _previousBrightness = null;
      } else {
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
      }
    } catch (_) {}
  }

  @override
  Future<void> playPaymentSuccessFeedback() async {
    try {
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      await HapticFeedback.mediumImpact();
    } catch (_) {}
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(AssetSource('sounds/paid_chime.wav'));
    } catch (_) {}
  }
}
