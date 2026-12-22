import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/core/frat_engine.dart';

void main() {
  group('Phase 5A: METAR Parsing, Proficiency & PAVE FRAT Engine', () {
    test(
        'Parses ceiling, fractional visibility, winds, gusts, and IFR category',
        () {
      final metrics = MetarMetrics.parse(
        'TJSJ 221956Z 09018G28KT 1 1/2SM -RA BKN007 OVC015 26/24 A2992',
      );

      expect(metrics.ceilingFt, 700);
      expect(metrics.visibilitySm, 1.5);
      expect(metrics.windSpeedKt, 18);
      expect(metrics.windGustKt, 28);
      expect(metrics.flightCategory, 'IFR');
    });

    test('Scores GREEN for current rested pilot in benign VFR conditions', () {
      final flights = [
        {
          'date': '2026-12-18',
          'aircraftType': 'C172',
          'totalTimeMin': 720, // 12 hrs in last 90d
          'nightLandings': 3,
        },
      ];

      final prof = FratEngine.computeProficiency(
        flights,
        aircraftType: 'C172',
        asOf: DateTime.utc(2026, 12, 22),
      );
      expect(prof.daysSinceLastFlight, 4);
      expect(prof.minutesInTypeLast90Days, 720);

      final wx = MetarMetrics.parse(
        'TJSJ 221856Z 08010KT 10SM FEW025 SCT045 28/21 A3002',
      );

      final result = FratEngine.evaluate(
        FratInput(
          isIfrFlight: false,
          isNightFlight: false,
          pilotFatigueScore: 0,
          pilotStressScore: 0,
          aircraftFamiliarityScore: 0,
          aircraftSquawksScore: 0,
          airspaceTerrainScore: 0,
          externalPressureScore: 0,
          proficiency: prof,
          metarMetrics: wx,
          personalMinimums: const PersonalMinimums(),
        ),
      );

      expect(result.riskBand, 'GREEN');
      expect(result.breachedMinimums, isEmpty);
      expect(result.totalScore, 0);
    });

    test('Escalates to RED and flags Personal Minimums breaches in gusty IFR',
        () {
      final prof = FratEngine.computeProficiency(
        [
          {
            'date': '2026-10-01', // 82 days ago (> 30d personal min)
            'aircraftType': 'C172',
            'totalTimeMin': 120, // 2 hrs (< 10h personal min)
            'nightLandings': 0,
          },
        ],
        aircraftType: 'C172',
        asOf: DateTime.utc(2026, 12, 22),
      );

      final wx = MetarMetrics.parse(
        'KJYO 222356Z 31022G30KT 1SM BR OVC006 05/04 A2978',
      );

      final result = FratEngine.evaluate(
        FratInput(
          isIfrFlight: true,
          isNightFlight: true,
          pilotFatigueScore: 5,
          pilotStressScore: 2,
          aircraftFamiliarityScore: 2,
          aircraftSquawksScore: 0,
          airspaceTerrainScore: 2,
          externalPressureScore: 5,
          proficiency: prof,
          metarMetrics: wx,
          personalMinimums: const PersonalMinimums(),
        ),
      );

      expect(result.riskBand, 'RED');
      expect(result.breachedMinimums.length, greaterThanOrEqualTo(4));
      expect(result.totalScore, greaterThan(25));
    });
  });
}
