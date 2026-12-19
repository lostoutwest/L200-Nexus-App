import 'package:shared_preferences/shared_preferences.dart';

enum HeritageLayout {
  a('HERITAGE A'),
  b('HERITAGE B'),
  classicA('CLASSIC A'),
  classicB('CLASSIC B');

  const HeritageLayout(this.label);

  final String label;
  bool get isClassic => this == classicA || this == classicB;
  bool get hasCenterTach => this == a || this == classicA;
}

enum GaugeKind {
  rpm('RPM', 'x1000', 0, 8, 8),
  speed('SPEED', 'km/h', 0, 160, 8),
  coolant('COOLANT B', '°C', 40, 120, 4),
  intake('COOLANT A', '°C', 40, 120, 4),
  coolantReference('COOLANT C', '°C', 40, 120, 4),
  oil('OIL PRESS', 'psi', 0, 150, 5),
  fuel('FUEL', '%', 0, 100, 4),
  afr('AFR', ':1', 8, 22, 7),
  vacuum('VACUUM', 'inHg', 0, 30, 3),
  volts('VOLTS', 'V', 8, 16, 4),
  egt('EGT', '°C', 0, 1000, 5),
  cabin('CABIN TEMP', '°C', -20, 60, 4);

  const GaugeKind(
    this.label,
    this.unit,
    this.minimum,
    this.maximum,
    this.divisions,
  );
  final String label;
  final String unit;
  final double minimum;
  final double maximum;
  final int divisions;
}

class HeritagePreferences {
  HeritageLayout layout = HeritageLayout.a;
  final Map<HeritageLayout, List<GaugeKind>> assignments = {
    HeritageLayout.a: [..._centerDefaults],
    HeritageLayout.b: [..._gridDefaults],
    HeritageLayout.classicA: [..._centerDefaults],
    HeritageLayout.classicB: [..._gridDefaults],
  };

  static const _centerDefaults = [
    GaugeKind.coolant,
    GaugeKind.oil,
    GaugeKind.afr,
    GaugeKind.fuel,
    GaugeKind.vacuum,
    GaugeKind.egt,
  ];
  static const _gridDefaults = [
    GaugeKind.rpm,
    GaugeKind.speed,
    GaugeKind.coolant,
    GaugeKind.oil,
    GaugeKind.fuel,
    GaugeKind.afr,
    GaugeKind.vacuum,
    GaugeKind.volts,
  ];

  static const _prefix = 'heritage.v1';

  Future<void> load() async {
    final storage = await SharedPreferences.getInstance();
    final savedLayout = storage.getString('$_prefix.layout');
    layout = HeritageLayout.values.firstWhere(
      (candidate) => candidate.name == savedLayout,
      orElse: () => HeritageLayout.a,
    );
    for (final entry in assignments.entries) {
      final saved = storage.getStringList('$_prefix.${entry.key.name}');
      if (saved == null || saved.length != entry.value.length) continue;
      for (var index = 0; index < saved.length; index++) {
        final matches = GaugeKind.values.where(
          (kind) => kind.name == saved[index],
        );
        if (matches.isNotEmpty) entry.value[index] = matches.first;
      }
    }
  }

  Future<void> save() async {
    final storage = await SharedPreferences.getInstance();
    final savedLayout = layout;
    final savedAssignments = {
      for (final entry in assignments.entries)
        entry.key: entry.value.map((kind) => kind.name).toList(),
    };
    if (!await storage.setString('$_prefix.layout', savedLayout.name)) {
      throw StateError('Unable to save dashboard layout');
    }
    for (final entry in savedAssignments.entries) {
      if (!await storage.setStringList(
        '$_prefix.${entry.key.name}',
        entry.value,
      )) {
        throw StateError('Unable to save gauge assignments');
      }
    }
  }
}
