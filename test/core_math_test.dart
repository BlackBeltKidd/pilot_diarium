import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/core/flight_time.dart';
import 'package:pilot_diarium/core/currency_and_audit.dart';

void main() {
  test('Parses LogTen H:MM and decimal strings without corruption', () {
    expect(FlightTime.parseToMinutes('1:30'), 90);
    expect(FlightTime.parseToMinutes('1.5'), 90);
    expect(FlightTime.parseToMinutes('0:45'), 45);
  });

  test('Eliminates 10 x 62-minute rounding drift under exact-minute policy',
      () {
    final legs = List.filled(10, 62); // 620 total minutes = 10h 20m
    expect(
      FlightTime.formatTotalDecimal(legs,
          policy: RoundingPolicy.sumPerFlightTenths),
      '10.0',
    );
    expect(
      FlightTime.formatTotalDecimal(legs,
          policy: RoundingPolicy.sumExactMinutesThenRound),
      '10.3',
    );
  });

  test('FAA 14 CFR 61.57(c)-(d) exact 6-calendar-month IFR & grace window', () {
    final flights = [
      {
        'date': '2026-06-05',
        'approachCount': 6,
        'holds': 1,
      }
    ];

    // Current through Dec 31, 2026
    final dec31 = RegulatoryEngine.evaluateFaaIfrCurrency(
      flights,
      asOf: DateTime.utc(2026, 12, 31),
    );
    expect(dec31.status, IfrStatus.current);

    // Grace period Jan 1 - Jun 30, 2027
    final jan1 = RegulatoryEngine.evaluateFaaIfrCurrency(
      flights,
      asOf: DateTime.utc(2027, 1, 1),
    );
    expect(jan1.status, IfrStatus.gracePeriod);

    final jun30 = RegulatoryEngine.evaluateFaaIfrCurrency(
      flights,
      asOf: DateTime.utc(2027, 6, 30),
    );
    expect(jun30.status, IfrStatus.gracePeriod);

    // IPC required starting Jul 1, 2027
    final jul1 = RegulatoryEngine.evaluateFaaIfrCurrency(
      flights,
      asOf: DateTime.utc(2027, 7, 1),
    );
    expect(jul1.status, IfrStatus.ipcRequired);
  });

  test('Auditor catches simulator mixed with aircraft Total Time', () {
    final warnings = RegulatoryEngine.auditFlight({
      'totalTime': 1.5,
      'simulator': 1.5,
    });
    expect(warnings.any((w) => w.code == 'SIM_MIXED_WITH_TOTAL'), isTrue);
  });
}
