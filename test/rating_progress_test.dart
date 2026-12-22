import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/core/rating_progress.dart';

void main() {
  group('Phase 4B: FAA 8710-1 Exact-Minute Matrix & Part 61 Progress', () {
    test(
        'Isolates ATD simulator time from Airplanes and caps IR sim credit at 20h',
        () {
      final flights = [
        {
          'aircraftClass': 'ASEL (Airplane Single-Engine Land)',
          'aircraftType': 'C172',
          'engineType': 'Piston',
          'totalTimeMin': 120,
          'picMin': 120,
          'xcAllMin': 120,
          'xc50nmMin': 120,
          'actualInstMin': 60,
          'dualReceivedMin': 60,
          'nightMin': 30,
          'nightLandings': 2,
          'isTAA': 1,
        },
        {
          'aircraftClass': 'Simulator',
          'aircraftType': 'REDBIRD',
          'simulatorType': 'AATD',
          'totalTimeMin': 0,
          'simulatorMin': 1500, // 25 hours in AATD
          'actualInstMin': 0,
          'simInstMin': 1500,
          'dualReceivedMin': 1500,
        },
      ];

      final summary = RatingProgressEngine.compute(flights);

      // Airplane total must remain strictly 2.0h (120 min), never 27.0h
      expect(summary.gridMin['Airplanes']!['Total'], 120);
      expect(summary.gridMin['Airplanes']!['SEL'], 120);
      expect(summary.gridCounts['Airplanes']!['Flights'], 1);
      expect(summary.gridCounts['Airplanes']!['Night_TOL'], 2);

      // Simulator hours belong strictly in ATD
      expect(summary.gridMin['ATD']!['Total'], 1500);
      expect(summary.gridMin['ATD']!['Inst'], 1500);

      // IR total instrument = 1h airplane + min(25h sim, 20h cap) = 21h (1260 min)
      final ir = summary.ratings.firstWhere((r) => r.id == 'ir');
      final irInstItem = ir.items[1];
      expect(irInstItem.loggedMin, 21 * 60);
      expect(irInstItem.isMet, isFalse);

      // Commercial TAA time tracks the 2h TAA flight
      final cpl = summary.ratings.firstWhere((r) => r.id == 'cpl');
      final taaItem = cpl.items.firstWhere((i) => i.label.contains('TAA'));
      expect(taaItem.loggedMin, 120);
    });

    test('Marks PPL ready when all 14 CFR 61.109 minimums are met', () {
      final flights = [
        {
          'aircraftClass': 'ASEL (Airplane Single-Engine Land)',
          'engineType': 'Piston',
          'totalTimeMin': 30 * 60,
          'dualReceivedMin': 22 * 60,
          'nightMin': 4 * 60,
          'simInstMin': 3 * 60,
        },
        {
          'aircraftClass': 'ASEL (Airplane Single-Engine Land)',
          'engineType': 'Piston',
          'totalTimeMin': 12 * 60,
          'soloMin': 12 * 60,
          'picMin': 12 * 60,
          'xcAllMin': 6 * 60,
          'xc50nmMin': 6 * 60,
        },
      ];

      final summary = RatingProgressEngine.compute(flights);
      final ppl = summary.ratings.firstWhere((r) => r.id == 'ppl');

      expect(ppl.isReady, isTrue);
      expect(ppl.overallProgress, 1.0);
    });
  });
}
