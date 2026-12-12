import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:torch_light/torch_light.dart';

class TorchService {
  static final TorchService _instance = TorchService._internal();
  factory TorchService() => _instance;
  TorchService._internal();

  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  bool _isTorchOn = false;
  DateTime _lastShakeTime = DateTime.fromMillisecondsSinceEpoch(0);

  void initialize({required bool Function() isEnabled}) {
    if (_accelerometerSubscription != null) return;

    _accelerometerSubscription = accelerometerEventStream().listen((event) {
      if (!isEnabled()) return;

      // Calculate acceleration magnitude (G force approximation)
      final double gX = event.x / 9.80665;
      final double gY = event.y / 9.80665;
      final double gZ = event.z / 9.80665;

      final double gForce = sqrt(gX * gX + gY * gY + gZ * gZ);

      // Threshold for shake detection (e.g. > 2.7g)
      if (gForce > 2.7) {
        final now = DateTime.now();
        // Debounce: prevent triggering more than once every 1.2 seconds
        if (now.difference(_lastShakeTime).inMilliseconds > 1200) {
          _lastShakeTime = now;
          _toggleTorch();
        }
      }
    });
  }

  Future<void> _toggleTorch() async {
    try {
      if (_isTorchOn) {
        await TorchLight.disableTorch();
        _isTorchOn = false;
        debugPrint('[TorchService] Torch turned OFF via shake');
      } else {
        await TorchLight.enableTorch();
        _isTorchOn = true;
        debugPrint('[TorchService] Torch turned ON via shake');
      }
    } catch (e) {
      debugPrint('[TorchService] Error toggling torch: $e');
      _isTorchOn = false;
    }
  }

  void dispose() {
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    try {
      if (_isTorchOn) {
        TorchLight.disableTorch();
        _isTorchOn = false;
      }
    } catch (_) {}
  }
}
