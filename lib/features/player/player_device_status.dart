import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../player/platform_channel_contract.dart';

class PlayerDeviceStatus {
  const PlayerDeviceStatus({
    this.batteryPercent,
    this.isCharging = false,
    this.receiveBytesPerSecond,
    this.networkType = PlayerNetworkType.other,
  });

  final int? batteryPercent;
  final bool isCharging;
  final int? receiveBytesPerSecond;
  final PlayerNetworkType networkType;

  static String speedLabel(int value) {
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(0)} KB/s';
    return '$value B/s';
  }

  factory PlayerDeviceStatus.fromMap(Map<Object?, Object?> value) =>
      PlayerDeviceStatus(
        batteryPercent: (value['batteryPercent'] as num?)?.toInt(),
        isCharging: value['isCharging'] as bool? ?? false,
        receiveBytesPerSecond: (value['receiveBytesPerSecond'] as num?)
            ?.toInt(),
        networkType: PlayerNetworkType.fromWireValue(
          value['networkType'] as String?,
        ),
      );
}

enum PlayerNetworkType {
  wifi,
  cellular,
  other;

  static PlayerNetworkType fromWireValue(String? value) => switch (value) {
    'wifi' => wifi,
    'cellular' => cellular,
    _ => other,
  };
}

class PlayerDeviceStatusReader {
  PlayerDeviceStatusReader._();

  static const _channel = MethodChannel(
    CovePlatformChannels.playerDeviceStatus,
  );

  static Future<PlayerDeviceStatus> read() async {
    try {
      final value = await _channel.invokeMethod<Map<Object?, Object?>>('read');
      return value == null
          ? const PlayerDeviceStatus()
          : PlayerDeviceStatus.fromMap(value);
    } on MissingPluginException {
      return const PlayerDeviceStatus();
    } on PlatformException {
      return const PlayerDeviceStatus();
    }
  }
}

class PlayerBufferingIndicator extends StatelessWidget {
  const PlayerBufferingIndicator({super.key, required this.status});
  final PlayerDeviceStatus status;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          const SizedBox.square(
            dimension: 36,
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2,
            ),
          ),
          if (status.receiveBytesPerSecond case final speed?)
            Positioned(
              top: 46,
              child: Text(
                PlayerDeviceStatus.speedLabel(speed),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                  shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
