import 'package:equatable/equatable.dart';

/// What the phone reports about itself, read through the native bridge.
///
/// Every field is optional on the wire: the Kotlin and Swift sides send what
/// their platform exposes, and the benchmark shows whatever arrived.
class DeviceProfile extends Equatable {
  const DeviceProfile({
    required this.model,
    required this.os,
    required this.cpuCores,
    this.manufacturer,
    this.chipset,
    this.totalRamBytes,
    this.availableRamBytes,
    this.thermalState,
    this.lowPowerMode,
  });

  factory DeviceProfile.fromMap(Map<Object?, Object?> map) {
    int? asInt(Object? v) => v is num ? v.toInt() : null;
    String? asString(Object? v) => v is String && v.isNotEmpty ? v : null;
    return DeviceProfile(
      model: asString(map['model']) ?? 'Unknown device',
      os: asString(map['os']) ?? 'Unknown OS',
      cpuCores: asInt(map['cpuCores']) ?? 0,
      manufacturer: asString(map['manufacturer']),
      chipset: asString(map['chipset']),
      totalRamBytes: asInt(map['totalRamBytes']),
      availableRamBytes: asInt(map['availableRamBytes']),
      thermalState: asString(map['thermalState']),
      lowPowerMode: map['lowPowerMode'] is bool
          ? map['lowPowerMode']! as bool
          : null,
    );
  }

  /// Used when the native side is missing, e.g. in widget tests.
  static const unknown = DeviceProfile(
    model: 'Unknown device',
    os: 'Unknown OS',
    cpuCores: 0,
  );

  final String model;
  final String os;
  final int cpuCores;
  final String? manufacturer;
  final String? chipset;
  final int? totalRamBytes;
  final int? availableRamBytes;

  /// `nominal`, `fair`, `serious` or `critical` on both platforms.
  final String? thermalState;
  final bool? lowPowerMode;

  String get displayName => [
    if (manufacturer != null && !model.startsWith(manufacturer!)) manufacturer,
    model,
  ].join(' ');

  String get ramLabel {
    final total = totalRamBytes;
    if (total == null) return 'RAM unknown';
    return '${(total / (1 << 30)).toStringAsFixed(1)} GB RAM';
  }

  Map<String, Object?> toMap() => {
    'model': model,
    'os': os,
    'cpuCores': cpuCores,
    'manufacturer': manufacturer,
    'chipset': chipset,
    'totalRamBytes': totalRamBytes,
    'availableRamBytes': availableRamBytes,
    'thermalState': thermalState,
    'lowPowerMode': lowPowerMode,
  };

  @override
  List<Object?> get props => [
    model,
    os,
    cpuCores,
    manufacturer,
    chipset,
    totalRamBytes,
    availableRamBytes,
    thermalState,
    lowPowerMode,
  ];
}
