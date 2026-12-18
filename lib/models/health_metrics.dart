/// Biometric readings synced from the LILYGO T-Watch (or Simulator Mode).
class HealthMetrics {
  final int steps;
  final int dailyGoal;
  final int heartRate;
  final int spo2;
  final int sleepMinutes;
  final int batteryLevel;
  final List<double> heartRateHistory;
  final List<double> spo2History;
  final List<double> sleepHistory;
  final DateTime lastUpdated;

  const HealthMetrics({
    required this.steps,
    required this.dailyGoal,
    required this.heartRate,
    required this.spo2,
    required this.sleepMinutes,
    required this.batteryLevel,
    required this.heartRateHistory,
    required this.spo2History,
    required this.sleepHistory,
    required this.lastUpdated,
  });

  factory HealthMetrics.initial() => HealthMetrics(
        steps: 6420,
        dailyGoal: 10000,
        heartRate: 76,
        spo2: 98,
        sleepMinutes: 440, // 7h 20m
        batteryLevel: 82,
        heartRateHistory: const [66, 74, 70, 79, 75, 73, 84, 77, 74, 76],
        spo2History: const [97, 98, 98, 97.5, 98, 99, 98, 98],
        sleepHistory: const [45, 78, 65, 50, 42, 68, 74, 60],
        lastUpdated: DateTime.now(),
      );

  double get stepsProgress => (steps / dailyGoal).clamp(0.0, 1.0);

  String get sleepFormatted {
    final h = sleepMinutes ~/ 60;
    final m = sleepMinutes % 60;
    return '${h}h ${m}m';
  }

  HealthMetrics copyWith({
    int? steps,
    int? dailyGoal,
    int? heartRate,
    int? spo2,
    int? sleepMinutes,
    int? batteryLevel,
    List<double>? heartRateHistory,
    List<double>? spo2History,
    List<double>? sleepHistory,
    DateTime? lastUpdated,
  }) {
    return HealthMetrics(
      steps: steps ?? this.steps,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      heartRate: heartRate ?? this.heartRate,
      spo2: spo2 ?? this.spo2,
      sleepMinutes: sleepMinutes ?? this.sleepMinutes,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      heartRateHistory: heartRateHistory ?? this.heartRateHistory,
      spo2History: spo2History ?? this.spo2History,
      sleepHistory: sleepHistory ?? this.sleepHistory,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}
