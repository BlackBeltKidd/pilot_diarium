import 'dart:math' as math;
import 'flight_time.dart';

typedef FlightRow = Map<String, dynamic>;
typedef FlightList = List<FlightRow>;
typedef StatIntMap = Map<String, int>;
typedef GridIntMap = Map<String, StatIntMap>;

class RatingRequirementItem {
  final String label;
  final String farRef;
  final int loggedMin;
  final int requiredMin;

  const RatingRequirementItem({
    required this.label,
    required this.farRef,
    required this.loggedMin,
    required this.requiredMin,
  });

  double get progress =>
      requiredMin <= 0 ? 1.0 : (loggedMin / requiredMin).clamp(0.0, 1.0);

  bool get isMet => loggedMin >= requiredMin;

  int get remainingMin => math.max(0, requiredMin - loggedMin);

  String get loggedFormatted => FlightTime.formatTotalDecimal([loggedMin]);

  String get requiredFormatted => FlightTime.formatTotalDecimal([requiredMin]);

  String get remainingFormatted =>
      FlightTime.formatTotalDecimal([remainingMin]);
}

class RatingProgressSummary {
  final String id;
  final String shortLabel;
  final String title;
  final String farRef;
  final List<RatingRequirementItem> items;

  const RatingProgressSummary({
    required this.id,
    required this.shortLabel,
    required this.title,
    required this.farRef,
    required this.items,
  });

  int get metCount => items.where((i) => i.isMet).length;

  bool get isReady => items.isNotEmpty && metCount == items.length;

  double get overallProgress {
    if (items.isEmpty) return 0.0;
    final sum = items.fold<double>(0.0, (acc, item) => acc + item.progress);
    return (sum / items.length).clamp(0.0, 1.0);
  }
}

class Faa8710Summary {
  final GridIntMap gridMin;
  final GridIntMap gridCounts;
  final StatIntMap classHoursMin;
  final List<RatingProgressSummary> ratings;

  const Faa8710Summary({
    required this.gridMin,
    required this.gridCounts,
    required this.classHoursMin,
    required this.ratings,
  });
}

class RatingProgressEngine {
  static const List<String> categories = [
    'Airplanes',
    'Rotorcraft',
    'Powered Lift',
    'Gliders',
    'Lighter than Air',
    'FFS (Simulator)',
    'FTD',
    'ATD',
    'Power-Parachute',
  ];

  static const Set<String> countColumns = {
    'Night_TOL',
    'Night_TOL_PIC',
    'Night_TOL_SIC',
    'Flights',
    'Aero_Tows',
    'Ground_Launches',
    'Powered_Launches',
  };

  static StatIntMap _emptyMinutes() => {
        'Total': 0,
        'Dual': 0,
        'Solo': 0,
        'PIC': 0,
        'SIC': 0,
        'XC_Dual': 0,
        'XC_Solo': 0,
        'XC_PIC': 0,
        'XC_SIC': 0,
        'Inst': 0,
        'Night_Dual': 0,
        'Night_PIC': 0,
        'Night_SIC': 0,
        'SEL': 0,
        'MEL': 0,
        'SES': 0,
        'MES': 0,
      };

  static StatIntMap _emptyCounts() => {
        'Night_TOL': 0,
        'Night_TOL_PIC': 0,
        'Night_TOL_SIC': 0,
        'Flights': 0,
        'Aero_Tows': 0,
        'Ground_Launches': 0,
        'Powered_Launches': 0,
      };

  static StatIntMap _emptyClassHours() => {
        'Airplane - SEL PIC': 0,
        'Airplane - SES PIC': 0,
        'Airplane - MEL PIC': 0,
        'Airplane - MES PIC': 0,
        'Airplane - SEL SIC': 0,
        'Airplane - SES SIC': 0,
        'Airplane - MEL SIC': 0,
        'Airplane - MES SIC': 0,
        'Airplane - SEL Instruct Rcvd': 0,
        'Airplane - SES Instruct Rcvd': 0,
        'Airplane - MEL Instruct Rcvd': 0,
        'Airplane - MES Instruct Rcvd': 0,
        'Rotorcraft - HEL': 0,
        'Rotorcraft - GYRO': 0,
        'LTA - Balloon': 0,
        'LTA - Airship': 0,
        'FFS ME': 0,
        'FTD ME': 0,
        'ATD ME': 0,
        'FFS SE': 0,
        'FTD SE': 0,
        'ATD SE': 0,
      };

  /// Computes exact integer-minute FAA Form 8710-1 totals and Part 61 rating progress.
  static Faa8710Summary compute(FlightList flights) {
    final GridIntMap gridMin = {
      for (final c in categories) c: _emptyMinutes(),
    };
    final GridIntMap gridCounts = {
      for (final c in categories) c: _emptyCounts(),
    };
    final StatIntMap classHoursMin = _emptyClassHours();

    void addMin(String cat, String col, int val) {
      if (val > 0 && gridMin[cat] != null && gridMin[cat]!.containsKey(col)) {
        gridMin[cat]![col] = gridMin[cat]![col]! + val;
      }
    }

    void addCount(String cat, String col, int val) {
      if (val > 0 &&
          gridCounts[cat] != null &&
          gridCounts[cat]!.containsKey(col)) {
        gridCounts[cat]![col] = gridCounts[cat]![col]! + val;
      }
    }

    // Trackers for Part 61 rating progress bars (in exact minutes)
    int allAircraftTotalMin = 0;
    int poweredAircraftMin = 0;
    int airplaneTotalMin = 0;
    int airplaneDualMin = 0;
    int airplaneSoloMin = 0;
    int airplaneSoloXcMin = 0;
    int airplanePicMin = 0;
    int airplanePicXcMin = 0;
    int airplaneXcAllMin = 0;
    int airplaneNightMin = 0;
    int airplaneInstMin = 0;
    int airplaneInstDualMin = 0;
    int complexTaaTurbineMin = 0;
    int melTotalMin = 0;
    int simInstCreditMin = 0;

    for (final f in flights) {
      final acClass = (f['aircraftClass']?.toString() ?? '').toLowerCase();
      final acType = (f['aircraftType']?.toString() ?? '').toLowerCase();
      final engineType = (f['engineType']?.toString() ?? '').toLowerCase();

      String cat = 'Airplanes';
      if (acClass.contains('rotor') ||
          acClass.contains('heli') ||
          acClass.contains('gyro')) {
        cat = 'Rotorcraft';
      } else if (acClass.contains('powered-lift') ||
          acClass.contains('powered lift')) {
        cat = 'Powered Lift';
      } else if (acClass.contains('glider')) {
        cat = 'Gliders';
      } else if (acClass.contains('lighter') ||
          acClass.contains('balloon') ||
          acClass.contains('airship')) {
        cat = 'Lighter than Air';
      } else if (acClass.contains('parachute') || acClass.contains('weight')) {
        cat = 'Power-Parachute';
      }

      final totalMin = _mins(f, 'totalTimeMin', 'totalTime');
      final dualMin = _mins(f, 'dualReceivedMin', 'dualReceived');
      final soloMin = _mins(f, 'soloMin', 'solo');
      final picMin = _mins(f, 'picMin', 'pic');
      final sicMin = _mins(f, 'sicMin', 'sic');
      final xcAllMin = _mins(f, 'xcAllMin', 'crossCountry');
      final xc50Min =
          f['xc50nmMin'] != null ? _asInt(f['xc50nmMin']) : xcAllMin;
      final instMin = _mins(f, 'actualInstMin', 'actualInstrument') +
          _mins(f, 'simInstMin', 'simulatedInstrument');
      final nightMin = _mins(f, 'nightMin', 'night');
      final simMin = _mins(f, 'simulatorMin', 'simulator');
      final nightTols = _asInt(f['nightTakeoffs']) + _asInt(f['nightLandings']);

      final isAMEL = acClass.contains('multi') && acClass.contains('land');
      final isASEL = acClass.contains('single') && acClass.contains('land');
      final isAMES = acClass.contains('multi') && acClass.contains('sea');
      final isASES = acClass.contains('single') && acClass.contains('sea');

      final bool isSimFlight = simMin > 0 || acClass.contains('sim');

      if (!isSimFlight) {
        if (totalMin > 0) {
          allAircraftTotalMin += totalMin;
          if (cat != 'Gliders' && cat != 'Lighter than Air') {
            poweredAircraftMin += totalMin;
          }

          addMin(cat, 'Total', totalMin);
          addMin(cat, 'Dual', dualMin);
          addMin(cat, 'Solo', soloMin);
          addMin(cat, 'PIC', picMin);
          addMin(cat, 'SIC', sicMin);
          addMin(cat, 'Inst', instMin);
          addCount(cat, 'Flights', 1);

          if (cat == 'Airplanes') {
            airplaneTotalMin += totalMin;
            airplaneDualMin += dualMin;
            airplaneSoloMin += soloMin;
            airplanePicMin += picMin;
            airplaneXcAllMin += xcAllMin;
            airplaneNightMin += nightMin;
            airplaneInstMin += instMin;
            airplaneInstDualMin += math.min(instMin, dualMin);

            if (isASEL) addMin(cat, 'SEL', totalMin);
            if (isAMEL) {
              addMin(cat, 'MEL', totalMin);
              melTotalMin += totalMin;
            }
            if (isASES) addMin(cat, 'SES', totalMin);
            if (isAMES) addMin(cat, 'MES', totalMin);

            final isComplex = f['isComplex'] == 1 || f['isComplex'] == true;
            final isTaa = f['isTAA'] == 1 || f['isTAA'] == true;
            final isTurbine =
                engineType.contains('turbo') || engineType.contains('jet');
            if (isComplex || isTaa || isTurbine) {
              complexTaaTurbineMin += totalMin;
            }
          }
        }

        if (xcAllMin > 0) {
          if (dualMin > 0) {
            addMin(cat, 'XC_Dual', math.min(xcAllMin, dualMin));
          }
          if (soloMin > 0) {
            final soloXc = math.min(xc50Min > 0 ? xc50Min : xcAllMin, soloMin);
            addMin(cat, 'XC_Solo', soloXc);
            if (cat == 'Airplanes') airplaneSoloXcMin += soloXc;
          }
          if (picMin > 0) {
            final picXc = math.min(xc50Min > 0 ? xc50Min : xcAllMin, picMin);
            addMin(cat, 'XC_PIC', math.min(xcAllMin, picMin));
            if (cat == 'Airplanes') airplanePicXcMin += picXc;
          }
          if (sicMin > 0) {
            addMin(cat, 'XC_SIC', math.min(xcAllMin, sicMin));
          }
        }

        if (nightMin > 0) {
          if (dualMin > 0) {
            addMin(cat, 'Night_Dual', math.min(nightMin, dualMin));
          }
          if (picMin > 0) {
            addMin(cat, 'Night_PIC', math.min(nightMin, picMin));
          }
          if (sicMin > 0) {
            addMin(cat, 'Night_SIC', math.min(nightMin, sicMin));
          }
        }

        if (nightTols > 0) {
          addCount(cat, 'Night_TOL', nightTols);
          if (picMin > 0) addCount(cat, 'Night_TOL_PIC', nightTols);
          if (sicMin > 0) addCount(cat, 'Night_TOL_SIC', nightTols);
        }

        if (isASEL) {
          classHoursMin['Airplane - SEL PIC'] =
              classHoursMin['Airplane - SEL PIC']! + picMin;
          classHoursMin['Airplane - SEL SIC'] =
              classHoursMin['Airplane - SEL SIC']! + sicMin;
          classHoursMin['Airplane - SEL Instruct Rcvd'] =
              classHoursMin['Airplane - SEL Instruct Rcvd']! + dualMin;
        } else if (isAMEL) {
          classHoursMin['Airplane - MEL PIC'] =
              classHoursMin['Airplane - MEL PIC']! + picMin;
          classHoursMin['Airplane - MEL SIC'] =
              classHoursMin['Airplane - MEL SIC']! + sicMin;
          classHoursMin['Airplane - MEL Instruct Rcvd'] =
              classHoursMin['Airplane - MEL Instruct Rcvd']! + dualMin;
        } else if (isASES) {
          classHoursMin['Airplane - SES PIC'] =
              classHoursMin['Airplane - SES PIC']! + picMin;
          classHoursMin['Airplane - SES SIC'] =
              classHoursMin['Airplane - SES SIC']! + sicMin;
          classHoursMin['Airplane - SES Instruct Rcvd'] =
              classHoursMin['Airplane - SES Instruct Rcvd']! + dualMin;
        } else if (isAMES) {
          classHoursMin['Airplane - MES PIC'] =
              classHoursMin['Airplane - MES PIC']! + picMin;
          classHoursMin['Airplane - MES SIC'] =
              classHoursMin['Airplane - MES SIC']! + sicMin;
          classHoursMin['Airplane - MES Instruct Rcvd'] =
              classHoursMin['Airplane - MES Instruct Rcvd']! + dualMin;
        }

        if (acClass.contains('heli')) {
          classHoursMin['Rotorcraft - HEL'] =
              classHoursMin['Rotorcraft - HEL']! + totalMin;
        }
        if (acClass.contains('gyro')) {
          classHoursMin['Rotorcraft - GYRO'] =
              classHoursMin['Rotorcraft - GYRO']! + totalMin;
        }
        if (acClass.contains('balloon')) {
          classHoursMin['LTA - Balloon'] =
              classHoursMin['LTA - Balloon']! + totalMin;
        }
        if (acClass.contains('airship')) {
          classHoursMin['LTA - Airship'] =
              classHoursMin['LTA - Airship']! + totalMin;
        }
      } else {
        final int simHoursMin = simMin > 0 ? simMin : totalMin;
        if (simHoursMin > 0) {
          final simType = (f['simulatorType']?.toString() ?? '').toLowerCase();
          String simCat = 'FFS (Simulator)';
          if (simType.contains('atd') ||
              simType.contains('batd') ||
              simType.contains('aatd') ||
              simType.contains('pcatd')) {
            simCat = 'ATD';
          } else if (simType.contains('ftd')) {
            simCat = 'FTD';
          }

          final simInst = instMin > 0 ? instMin : simHoursMin;
          simInstCreditMin += simInst;

          addMin(simCat, 'Total', simHoursMin);
          addMin(simCat, 'Dual', dualMin > 0 ? dualMin : simHoursMin);
          addMin(simCat, 'Inst', simInst);

          final isSimMulti = isAMEL ||
              isAMES ||
              simType.contains('multi') ||
              acType.contains('multi');
          final isSimSingle = isASEL ||
              isASES ||
              simType.contains('single') ||
              acType.contains('single');

          if (simCat == 'ATD') {
            if (isSimMulti) {
              classHoursMin['ATD ME'] = classHoursMin['ATD ME']! + simHoursMin;
            } else if (isSimSingle) {
              classHoursMin['ATD SE'] = classHoursMin['ATD SE']! + simHoursMin;
            }
          } else if (simCat == 'FTD') {
            if (isSimMulti) {
              classHoursMin['FTD ME'] = classHoursMin['FTD ME']! + simHoursMin;
            } else if (isSimSingle) {
              classHoursMin['FTD SE'] = classHoursMin['FTD SE']! + simHoursMin;
            }
          } else {
            if (isSimMulti) {
              classHoursMin['FFS ME'] = classHoursMin['FFS ME']! + simHoursMin;
            } else if (isSimSingle) {
              classHoursMin['FFS SE'] = classHoursMin['FFS SE']! + simHoursMin;
            }
          }
        }
      }
    }

    // Cap simulator instrument credit per FAA rules (20h for IR, 25h for ATP)
    final irTotalInstMin = airplaneInstMin +
        (simInstCreditMin > 20 * 60 ? 20 * 60 : simInstCreditMin);
    final atpTotalInstMin = airplaneInstMin +
        (simInstCreditMin > 25 * 60 ? 25 * 60 : simInstCreditMin);

    final ratings = <RatingProgressSummary>[
      RatingProgressSummary(
        id: 'ppl',
        shortLabel: 'Private',
        title: 'Private Pilot (ASEL)',
        farRef: '14 CFR § 61.109(a)',
        items: [
          RatingRequirementItem(
            label: 'Total Flight Time',
            farRef: '61.109(a)',
            loggedMin: airplaneTotalMin,
            requiredMin: 40 * 60,
          ),
          RatingRequirementItem(
            label: 'Dual Flight Training',
            farRef: '61.109(a)',
            loggedMin: airplaneDualMin,
            requiredMin: 20 * 60,
          ),
          RatingRequirementItem(
            label: 'Solo Flight Time',
            farRef: '61.109(a)(5)',
            loggedMin: airplaneSoloMin,
            requiredMin: 10 * 60,
          ),
          RatingRequirementItem(
            label: 'Solo Cross-Country',
            farRef: '61.109(a)(5)(i)',
            loggedMin: airplaneSoloXcMin,
            requiredMin: 5 * 60,
          ),
          RatingRequirementItem(
            label: 'Night Flight Time',
            farRef: '61.109(a)(2)',
            loggedMin: airplaneNightMin,
            requiredMin: 3 * 60,
          ),
          RatingRequirementItem(
            label: 'Instrument Training',
            farRef: '61.109(a)(3)',
            loggedMin: airplaneInstMin,
            requiredMin: 3 * 60,
          ),
        ],
      ),
      RatingProgressSummary(
        id: 'ir',
        shortLabel: 'Instrument',
        title: 'Instrument Rating (Airplane)',
        farRef: '14 CFR § 61.65(d)',
        items: [
          RatingRequirementItem(
            label: 'PIC Cross-Country (>50 NM)',
            farRef: '61.65(d)(1)',
            loggedMin: airplanePicXcMin,
            requiredMin: 50 * 60,
          ),
          RatingRequirementItem(
            label: 'Actual / Sim Instrument (incl. max 20h device)',
            farRef: '61.65(d)(2)',
            loggedMin: irTotalInstMin,
            requiredMin: 40 * 60,
          ),
          RatingRequirementItem(
            label: 'Instrument Dual Received',
            farRef: '61.65(d)(2)',
            loggedMin: airplaneInstDualMin,
            requiredMin: 15 * 60,
          ),
        ],
      ),
      RatingProgressSummary(
        id: 'cpl',
        shortLabel: 'Commercial',
        title: 'Commercial Pilot (ASEL)',
        farRef: '14 CFR § 61.129(a)',
        items: [
          RatingRequirementItem(
            label: 'Total Flight Time',
            farRef: '61.129(a)',
            loggedMin: allAircraftTotalMin,
            requiredMin: 250 * 60,
          ),
          RatingRequirementItem(
            label: 'Powered Aircraft Time',
            farRef: '61.129(a)(1)',
            loggedMin: poweredAircraftMin,
            requiredMin: 100 * 60,
          ),
          RatingRequirementItem(
            label: 'Pilot in Command (PIC)',
            farRef: '61.129(a)(2)',
            loggedMin: airplanePicMin,
            requiredMin: 100 * 60,
          ),
          RatingRequirementItem(
            label: 'PIC Cross-Country',
            farRef: '61.129(a)(2)(ii)',
            loggedMin: airplanePicXcMin,
            requiredMin: 50 * 60,
          ),
          RatingRequirementItem(
            label: 'Instrument Time',
            farRef: '61.129(a)(3)(i)',
            loggedMin: airplaneInstMin,
            requiredMin: 10 * 60,
          ),
          RatingRequirementItem(
            label: 'Complex / Turbine / TAA',
            farRef: '61.129(a)(3)(ii)',
            loggedMin: complexTaaTurbineMin,
            requiredMin: 10 * 60,
          ),
          RatingRequirementItem(
            label: 'Night Time',
            farRef: '61.129(a)(4)(ii)',
            loggedMin: airplaneNightMin,
            requiredMin: 5 * 60,
          ),
        ],
      ),
      RatingProgressSummary(
        id: 'atp',
        shortLabel: 'ATP',
        title: 'Airline Transport Pilot (Airplane)',
        farRef: '14 CFR § 61.159(a)',
        items: [
          RatingRequirementItem(
            label: 'Total Flight Time',
            farRef: '61.159(a)',
            loggedMin: allAircraftTotalMin,
            requiredMin: 1500 * 60,
          ),
          RatingRequirementItem(
            label: 'Cross-Country Time',
            farRef: '61.159(a)(1)',
            loggedMin: airplaneXcAllMin,
            requiredMin: 500 * 60,
          ),
          RatingRequirementItem(
            label: 'Pilot in Command (PIC)',
            farRef: '61.159(a)(5)',
            loggedMin: airplanePicMin,
            requiredMin: 250 * 60,
          ),
          RatingRequirementItem(
            label: 'Night Flight Time',
            farRef: '61.159(a)(2)',
            loggedMin: airplaneNightMin,
            requiredMin: 100 * 60,
          ),
          RatingRequirementItem(
            label: 'Instrument (incl. max 25h sim)',
            farRef: '61.159(a)(4)',
            loggedMin: atpTotalInstMin,
            requiredMin: 75 * 60,
          ),
          RatingRequirementItem(
            label: 'Multi-Engine Land (ATP-MEL)',
            farRef: '61.159(a)(3)',
            loggedMin: melTotalMin,
            requiredMin: 50 * 60,
          ),
        ],
      ),
    ];

    return Faa8710Summary(
      gridMin: gridMin,
      gridCounts: gridCounts,
      classHoursMin: classHoursMin,
      ratings: ratings,
    );
  }

  static int _mins(FlightRow f, String minKey, String legacyKey) {
    if (f[minKey] != null) return _asInt(f[minKey]);
    return FlightTime.parseToMinutes(f[legacyKey]);
  }

  static int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;
}
