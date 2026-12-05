class DurationFormatter {
  DurationFormatter._();

  static String mmssFromMs(int ms) {
    final totalSeconds = (ms / 1000).round().clamp(0, 86400);
    return mmssFromSeconds(totalSeconds);
  }

  static String mmssFromSeconds(int totalSeconds) {
    final clamped = totalSeconds.clamp(0, 864000);
    final minutes = clamped ~/ 60;
    final seconds = clamped % 60;
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');
    return '$mStr:$sStr';
  }

  static String compactMs(int ms) {
    final totalSeconds = (ms / 1000).round().clamp(0, 86400);
    if (totalSeconds < 60) {
      return '${totalSeconds}s';
    }
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return s == 0 ? '${m}m' : '${m}m ${s}s';
  }

  static String humanSeconds(int totalSeconds) {
    if (totalSeconds < 60) return '${totalSeconds}s';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    if (seconds == 0) return '$minutes min';
    return '${minutes}m ${seconds}s';
  }
}
