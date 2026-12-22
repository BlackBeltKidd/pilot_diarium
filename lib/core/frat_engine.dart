import 'flight_time.dart';

typedef FlightRow = Map<String, dynamic>;
typedef FlightList = List<FlightRow>;

class PersonalMinimums {
  final int minCeilingVfrFt;
  final int minCeilingIfrFt;
  final double minVisibilityVfrSm;
  final double minVisibilityIfrSm;
  final int maxWindKt;
  final int maxGustKt;
  final int maxDaysSinceLastFlight;
  final double minHoursLast90Days;

  const PersonalMinimums({
    this.minCeilingVfrFt = 3000,
    this.minCeilingIfrFt = 800,
    this.minVisibilityVfrSm = 5.0,
    this.minVisibilityIfrSm = 2.0,
    this.maxWindKt = 20,
    this.maxGustKt = 25,
    this.maxDaysSinceLastFlight = 30,
    this.minHoursLast90Days = 10.0,
  });

  PersonalMinimums copyWith({
    int? minCeilingVfrFt,
    int? minCeilingIfrFt,
    double? minVisibilityVfrSm,
    double? minVisibilityIfrSm,
    int? maxWindKt,
    int? maxGustKt,
    int? maxDaysSinceLastFlight,
    double? minHoursLast90Days,
  }) {
    return PersonalMinimums(
      minCeilingVfrFt: minCeilingVfrFt ?? this.minCeilingVfrFt,
      minCeilingIfrFt: minCeilingIfrFt ?? this.minCeilingIfrFt,
      minVisibilityVfrSm: minVisibilityVfrSm ?? this.minVisibilityVfrSm,
      minVisibilityIfrSm: minVisibilityIfrSm ?? this.minVisibilityIfrSm,
      maxWindKt: maxWindKt ?? this.maxWindKt,
      maxGustKt: maxGustKt ?? this.maxGustKt,
      maxDaysSinceLastFlight:
          maxDaysSinceLastFlight ?? this.maxDaysSinceLastFlight,
      minHoursLast90Days: minHoursLast90Days ?? this.minHoursLast90Days,
    );
  }
}

class MetarMetrics {
  final String rawMetar;
  final int? ceilingFt;
  final double? visibilitySm;
  final int? windSpeedKt;
  final int? windGustKt;
  final String? flightCategory;

  const MetarMetrics({
    required this.rawMetar,
    this.ceilingFt,
    this.visibilitySm,
    this.windSpeedKt,
    this.windGustKt,
    this.flightCategory,
  });

  /// Parses ceiling, visibility, wind/gusts, and FAA flight category from a raw METAR.
  static MetarMetrics parse(String rawMetar) {
    final upper = rawMetar.trim().toUpperCase();

    // 1. Visibility in statute miles
    double? visSm;
    final mixedFrac = RegExp(r'\b(\d+)\s+(\d+)/(\d+)SM\b').firstMatch(upper);
    final simpleFrac = RegExp(r'\b(\d+)/(\d+)SM\b').firstMatch(upper);
    final wholeVis = RegExp(r'\bP?(\d+)SM\b').firstMatch(upper);

    if (mixedFrac != null) {
      final w = double.parse(mixedFrac.group(1)!);
      final n = double.parse(mixedFrac.group(2)!);
      final d = double.parse(mixedFrac.group(3)!);
      if (d > 0) visSm = w + (n / d);
    } else if (simpleFrac != null) {
      final n = double.parse(simpleFrac.group(1)!);
      final d = double.parse(simpleFrac.group(2)!);
      if (d > 0) visSm = n / d;
    } else if (wholeVis != null) {
      visSm = double.tryParse(wholeVis.group(1)!);
    }

    // 2. Lowest BKN/OVC/VV ceiling (feet AGL)
    int? ceilingFt;
    for (final m in RegExp(r'\b(BKN|OVC|VV)(\d{3})\b').allMatches(upper)) {
      final hundreds = int.tryParse(m.group(2)!);
      if (hundreds != null) {
        final ft = hundreds * 100;
        if (ceilingFt == null || ft < ceilingFt) {
          ceilingFt = ft;
        }
      }
    }

    // 3. Wind speed & gusts (e.g., 09014G22KT or VRB05KT)
    int? windKt;
    int? gustKt;
    final windMatch = RegExp(r'\b(?:VRB|\d{3})(\d{2,3})(?:G(\d{2,3}))?KT\b')
        .firstMatch(upper);
    if (windMatch != null) {
      windKt = int.tryParse(windMatch.group(1)!);
      if (windMatch.group(2) != null) {
        gustKt = int.tryParse(windMatch.group(2)!);
      }
    }

    // 4. Flight category
    String? cat;
    if (visSm != null || ceilingFt != null) {
      if ((ceilingFt != null && ceilingFt < 500) ||
          (visSm != null && visSm < 1.0)) {
        cat = 'LIFR';
      } else if ((ceilingFt != null && ceilingFt < 1000) ||
          (visSm != null && visSm < 3.0)) {
        cat = 'IFR';
      } else if ((ceilingFt != null && ceilingFt <= 3000) ||
          (visSm != null && visSm <= 5.0)) {
        cat = 'MVFR';
      } else {
        cat = 'VFR';
      }
    }

    return MetarMetrics(
      rawMetar: rawMetar.trim(),
      ceilingFt: ceilingFt,
      visibilitySm: visSm,
      windSpeedKt: windKt,
      windGustKt: gustKt,
      flightCategory: cat,
    );
  }
}

class PilotProficiencySnapshot {
  final int? daysSinceLastFlight;
  final int minutesLast30Days;
  final int minutesLast90Days;
  final int minutesInTypeLast90Days;
  final int nightLandingsLast90Days;
  final String? selectedAircraftType;

  const PilotProficiencySnapshot({
    this.daysSinceLastFlight,
    required this.minutesLast30Days,
    required this.minutesLast90Days,
    required this.minutesInTypeLast90Days,
    required this.nightLandingsLast90Days,
    this.selectedAircraftType,
  });
}

class FratInput {
  final bool isIfrFlight;
  final bool isNightFlight;
  final int pilotFatigueScore; // 0, 2, 5
  final int pilotStressScore; // 0, 2, 5
  final int aircraftFamiliarityScore; // 0, 2, 4
  final int aircraftSquawksScore; // 0, 2, 5
  final int airspaceTerrainScore; // 0, 2, 5
  final int externalPressureScore; // 0, 2, 5
  final PilotProficiencySnapshot proficiency;
  final MetarMetrics? metarMetrics;
  final PersonalMinimums personalMinimums;

  const FratInput({
    required this.isIfrFlight,
    required this.isNightFlight,
    required this.pilotFatigueScore,
    required this.pilotStressScore,
    required this.aircraftFamiliarityScore,
    required this.aircraftSquawksScore,
    required this.airspaceTerrainScore,
    required this.externalPressureScore,
    required this.proficiency,
    this.metarMetrics,
    required this.personalMinimums,
  });
}

class FratResult {
  final int pilotScore;
  final int aircraftScore;
  final int environmentScore;
  final int externalPressureScore;
  final int totalScore;
  final String riskBand; // 'GREEN', 'YELLOW', 'RED'
  final List<String> breachedMinimums;
  final List<String> autoFactors;
  final String guidance;

  const FratResult({
    required this.pilotScore,
    required this.aircraftScore,
    required this.environmentScore,
    required this.externalPressureScore,
    required this.totalScore,
    required this.riskBand,
    required this.breachedMinimums,
    required this.autoFactors,
    required this.guidance,
  });
}

class FratEngine {
  /// Auto-computes recent pilot proficiency directly from SQLite flight history.
  static PilotProficiencySnapshot computeProficiency(
    FlightList flights, {
    String? aircraftType,
    DateTime? asOf,
  }) {
    final now = (asOf ?? DateTime.now()).toUtc();
    final targetType = aircraftType?.trim().toUpperCase();

    DateTime? latestDate;
    int min30 = 0;
    int min90 = 0;
    int minType90 = 0;
    int nightLdg90 = 0;

    for (final f in flights) {
      final parsed = DateTime.tryParse(f['date']?.toString() ?? '');
      if (parsed == null) continue;
      final fUtc = DateTime.utc(parsed.year, parsed.month, parsed.day);
      final daysAgo = now.difference(fUtc).inDays;
      if (daysAgo < 0) continue;

      if (latestDate == null || fUtc.isAfter(latestDate)) {
        latestDate = fUtc;
      }

      final mins = f['totalTimeMin'] != null
          ? (int.tryParse(f['totalTimeMin'].toString()) ?? 0)
          : FlightTime.parseToMinutes(f['totalTime']);

      if (daysAgo <= 30) min30 += mins;
      if (daysAgo <= 90) {
        min90 += mins;
        nightLdg90 += int.tryParse(f['nightLandings']?.toString() ?? '0') ?? 0;
        if (targetType != null && targetType.isNotEmpty) {
          final rowType = f['aircraftType']?.toString().trim().toUpperCase();
          if (rowType == targetType) {
            minType90 += mins;
          }
        }
      }
    }

    final daysSinceLast =
        latestDate != null ? now.difference(latestDate).inDays : null;

    return PilotProficiencySnapshot(
      daysSinceLastFlight: daysSinceLast,
      minutesLast30Days: min30,
      minutesLast90Days: min90,
      minutesInTypeLast90Days: minType90,
      nightLandingsLast90Days: nightLdg90,
      selectedAircraftType:
          (targetType != null && targetType.isNotEmpty) ? targetType : null,
    );
  }

  /// Evaluates FAASTeam PAVE risk score and checks Personal Minimums breaches.
  static FratResult evaluate(FratInput input) {
    final List<String> breaches = [];
    final List<String> autoFactors = [];

    // --- P: PILOT ---
    int pilotScore = input.pilotFatigueScore + input.pilotStressScore;
    final daysSince = input.proficiency.daysSinceLastFlight;
    if (daysSince == null) {
      pilotScore += 3;
      autoFactors.add('+3 Pilot: No recent flights found in logbook');
    } else if (daysSince > input.personalMinimums.maxDaysSinceLastFlight) {
      pilotScore += 4;
      breaches.add(
        'Last flight was $daysSince days ago (Personal Min:${input.personalMinimums.maxDaysSinceLastFlight} days)',
      );
      autoFactors.add('+4 Pilot: $daysSince days since last flight');
    } else if (daysSince > 14) {
      pilotScore += 2;
      autoFactors.add('+2 Pilot: $daysSince days since last flight');
    }

    final minReq90 = (input.personalMinimums.minHoursLast90Days * 60).round();
    if (input.proficiency.minutesLast90Days < minReq90) {
      pilotScore += 2;
      final loggedHrs =
          FlightTime.formatTotalDecimal([input.proficiency.minutesLast90Days]);
      breaches.add(
        '90-day flight time is $loggedHrs hrs (Personal Min:${input.personalMinimums.minHoursLast90Days.toStringAsFixed(1)} hrs)',
      );
      autoFactors.add('+2 Pilot: Low 90-day recency ($loggedHrs hrs)');
    }

    // --- A: AIRCRAFT ---
    int aircraftScore =
        input.aircraftFamiliarityScore + input.aircraftSquawksScore;
    if (input.proficiency.selectedAircraftType != null &&
        input.proficiency.minutesInTypeLast90Days < 180) {
      aircraftScore += 2;
      final typeHrs = FlightTime.formatTotalDecimal(
        [input.proficiency.minutesInTypeLast90Days],
      );
      autoFactors.add(
        '+2 Aircraft: Only $typeHrs hrs in${input.proficiency.selectedAircraftType} (last 90d)',
      );
    }

    // --- V: ENVIRONMENT ---
    int envScore = input.airspaceTerrainScore;
    if (input.isNightFlight) {
      envScore += 3;
      autoFactors.add('+3 Environment: Night operations');
      if (input.proficiency.nightLandingsLast90Days < 3) {
        envScore += 2;
        autoFactors.add(
          '+2 Environment: Fewer than 3 night landings in last 90 days',
        );
      }
    }
    if (input.isIfrFlight) {
      envScore += 2;
      autoFactors.add('+2 Environment: IFR flight plan');
    }

    final wx = input.metarMetrics;
    if (wx != null) {
      switch (wx.flightCategory) {
        case 'MVFR':
          envScore += 2;
          autoFactors.add('+2 Weather: MVFR conditions');
          break;
        case 'IFR':
          envScore += 4;
          autoFactors.add('+4 Weather: IFR conditions');
          break;
        case 'LIFR':
          envScore += 6;
          autoFactors.add('+6 Weather: LIFR conditions');
          break;
      }

      final minCeil = input.isIfrFlight
          ? input.personalMinimums.minCeilingIfrFt
          : input.personalMinimums.minCeilingVfrFt;
      if (wx.ceilingFt != null && wx.ceilingFt! < minCeil) {
        envScore += 3;
        breaches.add(
          'Ceiling ${wx.ceilingFt} ft AGL is below personal minimum ($minCeil ft)',
        );
      }

      final minVis = input.isIfrFlight
          ? input.personalMinimums.minVisibilityIfrSm
          : input.personalMinimums.minVisibilityVfrSm;
      if (wx.visibilitySm != null && wx.visibilitySm! < minVis) {
        envScore += 3;
        breaches.add(
          'Visibility ${wx.visibilitySm!.toStringAsFixed(1)} SM is below personal minimum (${minVis.toStringAsFixed(1)} SM)',
        );
      }

      if (wx.windSpeedKt != null &&
          wx.windSpeedKt! > input.personalMinimums.maxWindKt) {
        envScore += 2;
        breaches.add(
          'Sustained wind ${wx.windSpeedKt} kt exceeds personal max (${input.personalMinimums.maxWindKt} kt)',
        );
      }
      if (wx.windGustKt != null &&
          wx.windGustKt! > input.personalMinimums.maxGustKt) {
        envScore += 3;
        breaches.add(
          'Wind gusts ${wx.windGustKt} kt exceed personal max (${input.personalMinimums.maxGustKt} kt)',
        );
      }
    }

    // --- E: EXTERNAL PRESSURES ---
    final int extScore = input.externalPressureScore;

    final int total = pilotScore + aircraftScore + envScore + extScore;

    // Banding with Personal Minimums escalation
    String band;
    if (total > 25 || breaches.length >= 2) {
      band = 'RED';
    } else if (total > 15 || breaches.isNotEmpty) {
      band = 'YELLOW';
    } else {
      band = 'GREEN';
    }

    final String guidance;
    if (band == 'RED') {
      guidance =
          'High risk detected. Delay, cancel, fly with a CFI, or eliminate major hazards before departure.';
    } else if (band == 'YELLOW') {
      guidance =
          'Elevated risk. Document specific mitigations below (e.g., extra fuel, alternate airport, daytime departure) before flying.';
    } else {
      guidance =
          'Lower risk band. Even Green scores require PIC vigilance—verify NOTAMs, TFRs, and aircraft performance.';
    }

    return FratResult(
      pilotScore: pilotScore,
      aircraftScore: aircraftScore,
      environmentScore: envScore,
      externalPressureScore: extScore,
      totalScore: total,
      riskBand: band,
      breachedMinimums: breaches,
      autoFactors: autoFactors,
      guidance: guidance,
    );
  }
}
