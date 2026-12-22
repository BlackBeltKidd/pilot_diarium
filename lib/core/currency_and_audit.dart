import 'flight_time.dart';

enum IfrStatus { current, gracePeriod, ipcRequired }

class IfrCurrencyResult {
  final IfrStatus status;
  final int approachesIn6CalMonths;
  final int holdsIn6CalMonths;
  final DateTime? currentThrough;
  final DateTime? graceThrough;

  const IfrCurrencyResult({
    required this.status,
    required this.approachesIn6CalMonths,
    required this.holdsIn6CalMonths,
    this.currentThrough,
    this.graceThrough,
  });
}

enum AuditSeverity { warning, error }

class AuditFinding {
  final String code;
  final AuditSeverity severity;
  final String message;

  const AuditFinding({
    required this.code,
    required this.severity,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'severity': severity.name,
        'message': message,
      };
}

class RegulatoryEngine {
  /// Exact FAA 14 CFR § 61.57(c)-(d) IFR Currency evaluator.
  /// Uses true calendar-month lookbacks (never crude 180-day subtraction)
  /// and enforces BOTH 6 approaches AND holding procedures, plus IPC resets.
  static IfrCurrencyResult evaluateFaaIfrCurrency(
    List<Map<String, dynamic>> flights, {
    DateTime? asOf,
  }) {
    final now = (asOf ?? DateTime.now()).toUtc();
    final today = DateTime.utc(now.year, now.month, now.day, 23, 59, 59);

    // 14 CFR 61.57(c): preceding 6 calendar months from the 1st of that month
    final sixCalStart = DateTime.utc(now.year, now.month - 6, 1);
    // 14 CFR 61.57(d): 6-month grace period extends lookback to 12 calendar months
    final twelveCalStart = DateTime.utc(now.year, now.month - 12, 1);

    int approaches6 = 0;
    int holds6 = 0;
    int approaches12 = 0;
    int holds12 = 0;
    DateTime? latestIpcDate;
    final List<DateTime> qualifyingEvents = [];

    for (final f in flights) {
      final parsed = DateTime.tryParse(f['date']?.toString() ?? '');
      if (parsed == null) continue;
      final fDate = DateTime.utc(parsed.year, parsed.month, parsed.day);
      if (fDate.isAfter(today)) continue;

      final appCount = _countApproaches(f);
      final holds = int.tryParse(f['holds']?.toString() ?? '0') ?? 0;
      final isIpc = f['isIpc'] == 1 ||
          (f['remarks']?.toString().toUpperCase().contains('IPC') ?? false);

      if (isIpc && (latestIpcDate == null || fDate.isAfter(latestIpcDate))) {
        latestIpcDate = fDate;
      }

      if (!fDate.isBefore(sixCalStart)) {
        approaches6 += appCount;
        holds6 += holds;
      }
      if (!fDate.isBefore(twelveCalStart)) {
        approaches12 += appCount;
        holds12 += holds;
        for (int i = 0; i < appCount; i++) {
          qualifyingEvents.add(fDate);
        }
      }
    }

    // Check if an IPC within 6 or 12 calendar months keeps pilot current/grace
    if (latestIpcDate != null) {
      final ipcCurrentEnd = _endOfOffsetCalendarMonth(latestIpcDate, 6);
      final ipcGraceEnd = _endOfOffsetCalendarMonth(latestIpcDate, 12);
      if (!today.isAfter(ipcCurrentEnd)) {
        return IfrCurrencyResult(
          status: IfrStatus.current,
          approachesIn6CalMonths: approaches6,
          holdsIn6CalMonths: holds6,
          currentThrough: ipcCurrentEnd,
          graceThrough: ipcGraceEnd,
        );
      }
      if (!today.isAfter(ipcGraceEnd) && !(approaches6 >= 6 && holds6 >= 1)) {
        return IfrCurrencyResult(
          status: IfrStatus.gracePeriod,
          approachesIn6CalMonths: approaches6,
          holdsIn6CalMonths: holds6,
          currentThrough: ipcCurrentEnd,
          graceThrough: ipcGraceEnd,
        );
      }
    }

    // Sort newest first to compute exact expiration month of the 6th approach
    qualifyingEvents.sort((a, b) => b.compareTo(a));
    DateTime? currentThrough;
    DateTime? graceThrough;
    if (qualifyingEvents.length >= 6) {
      final sixthNewest = qualifyingEvents[5];
      currentThrough = _endOfOffsetCalendarMonth(sixthNewest, 6);
      graceThrough = _endOfOffsetCalendarMonth(sixthNewest, 12);
    }

    if (approaches6 >= 6 && holds6 >= 1) {
      return IfrCurrencyResult(
        status: IfrStatus.current,
        approachesIn6CalMonths: approaches6,
        holdsIn6CalMonths: holds6,
        currentThrough: currentThrough,
        graceThrough: graceThrough,
      );
    }

    if (approaches12 >= 6 && holds12 >= 1) {
      return IfrCurrencyResult(
        status: IfrStatus.gracePeriod,
        approachesIn6CalMonths: approaches6,
        holdsIn6CalMonths: holds6,
        currentThrough: currentThrough,
        graceThrough: graceThrough,
      );
    }

    return IfrCurrencyResult(
      status: IfrStatus.ipcRequired,
      approachesIn6CalMonths: approaches6,
      holdsIn6CalMonths: holds6,
    );
  }

  /// Always-on non-blocking audit checks for a single flight row.
  /// Warnings tag entries as "Needs Review" without blocking the pilot from saving.
  static List<AuditFinding> auditFlight(Map<String, dynamic> f) {
    final List<AuditFinding> findings = [];

    final total = _mins(f, 'totalTimeMin', 'totalTime');
    final pic = _mins(f, 'picMin', 'pic');
    final sic = _mins(f, 'sicMin', 'sic');
    final night = _mins(f, 'nightMin', 'night');
    final xc = _mins(f, 'xcAllMin', 'crossCountry');
    final actualImc = _mins(f, 'actualInstMin', 'actualInstrument');
    final simInst = _mins(f, 'simInstMin', 'simulatedInstrument');
    final simDev = _mins(f, 'simulatorMin', 'simulator');
    final dualRcvd = _mins(f, 'dualReceivedMin', 'dualReceived');
    final dualGiven = _mins(f, 'dualGivenMin', 'dualGiven');
    final nightLdg = int.tryParse(f['nightLandings']?.toString() ?? '0') ?? 0;

    // 1. Simulator time must never pollute aircraft Total Time (14 CFR 61.51(j))
    if (simDev > 0 && total > 0) {
      findings.add(const AuditFinding(
        code: 'SIM_MIXED_WITH_TOTAL',
        severity: AuditSeverity.error,
        message:
            'Simulator time and aircraft Total Time are both non-zero. Keep device sessions isolated for FAA 8710-1.',
      ));
    }

    // 2. Column bounds against Total Time (for real aircraft flights)
    if (total > 0) {
      if (pic > total) {
        findings.add(const AuditFinding(
          code: 'PIC_EXCEEDS_TOTAL',
          severity: AuditSeverity.error,
          message: 'PIC time exceeds Total Flight Time.',
        ));
      }
      if (sic > total) {
        findings.add(const AuditFinding(
          code: 'SIC_EXCEEDS_TOTAL',
          severity: AuditSeverity.error,
          message: 'SIC time exceeds Total Flight Time.',
        ));
      }
      if (night > total) {
        findings.add(const AuditFinding(
          code: 'NIGHT_EXCEEDS_TOTAL',
          severity: AuditSeverity.error,
          message: 'Night time exceeds Total Flight Time.',
        ));
      }
      if (xc > total) {
        findings.add(const AuditFinding(
          code: 'XC_EXCEEDS_TOTAL',
          severity: AuditSeverity.error,
          message: 'Cross-Country time exceeds Total Flight Time.',
        ));
      }
      if (actualImc + simInst > total) {
        findings.add(const AuditFinding(
          code: 'INST_EXCEEDS_TOTAL',
          severity: AuditSeverity.warning,
          message: 'Actual + Simulated Instrument exceeds Total Flight Time.',
        ));
      }
      if (dualGiven > pic) {
        findings.add(const AuditFinding(
          code: 'DUAL_GIVEN_EXCEEDS_PIC',
          severity: AuditSeverity.warning,
          message:
              'Dual Given exceeds PIC time (CFIs typically log PIC under 14 CFR 61.51(e)(3)).',
        ));
      }
    }

    // 3. Operational sanity checks
    if (nightLdg > 0 && night == 0) {
      findings.add(const AuditFinding(
        code: 'NIGHT_LDG_WITHOUT_NIGHT_TIME',
        severity: AuditSeverity.warning,
        message: 'Night landings logged with 0.0 Night flight time.',
      ));
    }
    if (dualRcvd > 0 &&
        (f['instructorSignaturePath']?.toString().trim().isEmpty ?? true)) {
      findings.add(const AuditFinding(
        code: 'UNSIGNED_DUAL',
        severity: AuditSeverity.warning,
        message: 'Dual Received logged without an instructor signature.',
      ));
    }

    return findings;
  }

  static int _mins(Map<String, dynamic> f, String minKey, String legacyKey) {
    if (f[minKey] != null) return int.tryParse(f[minKey].toString()) ?? 0;
    return FlightTime.parseToMinutes(f[legacyKey]);
  }

  static int _countApproaches(Map<String, dynamic> f) {
    int count = 0;
    for (final key in ['approach1', 'approach2', 'approach3']) {
      final val = f[key]?.toString().trim() ?? '';
      if (val.isNotEmpty) count++;
    }
    final extraCount = int.tryParse(f['approachCount']?.toString() ?? '0') ?? 0;
    return extraCount > count ? extraCount : count;
  }

  static DateTime _endOfOffsetCalendarMonth(DateTime start, int months) {
    // Day 0 of (month + months + 1) gives the exact last day of the target month
    return DateTime.utc(start.year, start.month + months + 1, 0, 23, 59, 59);
  }
}
