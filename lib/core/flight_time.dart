/// Exact integer-minute aviation time math.
/// Eliminates IEEE-754 floating-point drift and LogTen H:MM parsing bugs.
enum RoundingPolicy {
  /// Sum exact minutes across all flights first, then convert to decimal tenths.
  sumExactMinutesThenRound,

  /// Round each individual flight to 0.1 hr (6-minute rule), then sum tenths.
  sumPerFlightTenths,
}

class FlightTime {
  /// Parses decimal hours ("1.5", "0.2"), H:MM ("1:30"), or HHMM ("0130")
  /// into exact integer minutes.
  static int parseToMinutes(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw * 60;
    if (raw is double) return (raw * 60.0).round();

    final text = raw.toString().trim();
    if (text.isEmpty) return 0;

    // 1. Handle H:MM or HH:MM format (e.g., LogTen Pro "1:30" or "12:45")
    if (text.contains(':')) {
      final parts = text.split(':');
      if (parts.length >= 2) {
        final hours =
            int.tryParse(parts[0].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        final mins =
            int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        return (hours * 60) + mins;
      }
    }

    // 2. Handle standard decimal hours (e.g., "1.4", "0.75")
    final cleaned = text.replaceAll(RegExp(r'[^0-9.]'), '');
    final decimalHours = double.tryParse(cleaned);
    if (decimalHours == null) return 0;
    return (decimalHours * 60.0).round();
  }

  /// Standard FAA / aviation 6-minute conversion from integer minutes to tenths
  /// (returns integer tenths: e.g., 62 min -> 10 tenths = 1.0 hr; 63 min -> 11 tenths = 1.1 hr).
  static int minutesToTenths(int totalMinutes) {
    if (totalMinutes <= 0) return 0;
    final wholeHours = totalMinutes ~/ 60;
    final rem = totalMinutes % 60;
    // 0-2 -> .0, 3-8 -> .1, 9-14 -> .2, ..., 57-59 -> +1.0
    final extraTenths = (rem + 3) ~/ 6;
    return (wholeHours * 10) + extraTenths;
  }

  /// Aggregates a list of flight minute values under the chosen policy
  /// and returns exact decimal string ("10.3").
  static String formatTotalDecimal(
    Iterable<int> flightMinutes, {
    RoundingPolicy policy = RoundingPolicy.sumExactMinutesThenRound,
  }) {
    final int totalTenths;
    if (policy == RoundingPolicy.sumExactMinutesThenRound) {
      final sumMin = flightMinutes.fold<int>(0, (sum, m) => sum + m);
      totalTenths = minutesToTenths(sumMin);
    } else {
      totalTenths = flightMinutes.fold<int>(
        0,
        (sum, m) => sum + minutesToTenths(m),
      );
    }
    return '${totalTenths ~/ 10}.${totalTenths % 10}';
  }

  /// Formats exact integer minutes as "H:MM" (e.g., 620 -> "10:20").
  static String formatHHMM(int totalMinutes) {
    final safe = totalMinutes < 0 ? 0 : totalMinutes;
    final h = safe ~/ 60;
    final m = safe % 60;
    return '$h:${m.toString().padLeft(2, '0')}';
  }

  /// Converts exact integer minutes to decimal double for chart libraries (fl_chart).
  static double minutesToDecimalDouble(int totalMinutes) {
    return minutesToTenths(totalMinutes) / 10.0;
  }
}
