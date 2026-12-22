import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pilot_diarium/core/solar_twilight.dart';
import 'package:pilot_diarium/data/weather_api_service.dart';

void main() {
  group('Phase 3B: NOAA Great-Circle Civil Twilight', () {
    test('TJSJ -> KMIA dusk sector separates civil twilight from sunset', () {
      // Dec 20, 2026 | 21:00Z to 23:45Z (165 min)
      final result = SolarTwilight.calculateGreatCircleNight(
        depLat: 18.4394,
        depLon: -66.0018,
        arrLat: 25.7959,
        arrLon: -80.2870,
        startUtc: DateTime.utc(2026, 12, 20, 21, 0),
        endUtc: DateTime.utc(2026, 12, 20, 23, 45),
      );

      expect(result.totalDurationMin, 165);
      // Civil twilight night ~63 min (1.05 hrs) vs sunset ~96 min (1.60 hrs)
      expect(result.civilTwilightNightMin, inInclusiveRange(58, 68));
      expect(result.sunsetNightMin, inInclusiveRange(90, 102));
      expect(
        result.sunsetNightMin - result.civilTwilightNightMin,
        greaterThanOrEqualTo(25),
      );
      // Arrival 23:45Z at KMIA is >1 hour after ~22:35Z sunset -> qualifies 61.57(b)
      expect(result.qualifiesForNightCurrencyLanding, isTrue);
    });

    test('KJFK -> EGLL eastbound transatlantic night calculation', () {
      // Dec 20, 2026 21:00Z -> Dec 21, 2026 04:00Z (420 min)
      final result = SolarTwilight.calculateGreatCircleNight(
        depLat: 40.6413,
        depLon: -73.7781,
        arrLat: 51.4700,
        arrLon: -0.4543,
        startUtc: DateTime.utc(2026, 12, 20, 21, 0),
        endUtc: DateTime.utc(2026, 12, 21, 4, 0),
      );

      expect(result.totalDurationMin, 420);
      expect(result.civilTwilightNightMin, inInclusiveRange(378, 392));
      expect(result.qualifiesForNightCurrencyLanding, isTrue);
    });

    test('Midday Caribbean flight logs 0 night minutes', () {
      final result = SolarTwilight.calculateGreatCircleNight(
        depLat: 18.4566,
        depLon: -66.0982,
        arrLat: 18.0410,
        arrLon: -63.1089,
        startUtc: DateTime.utc(2026, 6, 15, 14, 0),
        endUtc: DateTime.utc(2026, 6, 15, 15, 30),
      );

      expect(result.civilTwilightNightMin, 0);
      expect(result.sunsetNightMin, 0);
      expect(result.qualifiesForNightCurrencyLanding, isFalse);
    });
  });

  group('Phase 3B: UTC Weather, IEM Archive & Flight Category', () {
    test('toTargetUtc preserves Zulu hours without local timezone shift', () {
      final utc = WeatherApiService.toTargetUtc(
        DateTime(2025, 11, 15),
        const TimeOfDay(hour: 14, minute: 30),
        isUtc: true,
      );

      expect(utc.isUtc, isTrue);
      expect(utc.hour, 14);
      expect(utc.minute, 30);
    });

    test('pickClosestIemMetar selects nearest observation in UTC', () {
      const sampleCsv = 'station,valid,metar\n'
          'TJSJ,2025-11-15 13:56,TJSJ 151356Z 09010KT 10SM FEW025 29/23 A2998\n'
          'TJSJ,2025-11-15 14:56,TJSJ 151456Z 10012KT 10SM SCT028 30/23 A2997\n';

      final picked = WeatherApiService.pickClosestIemMetar(
        sampleCsv,
        DateTime.utc(2025, 11, 15, 14, 45),
      );

      expect(picked, contains('151456Z'));
    });

    test('classifyFlightCategory distinguishes VFR, MVFR, IFR, and LIFR', () {
      expect(
        WeatherApiService.classifyFlightCategory(
          'TJSJ 202156Z 08012KT 10SM FEW025 SCT045 28/21 A3002',
        ),
        'VFR',
      );
      expect(
        WeatherApiService.classifyFlightCategory(
          'KJYO 202156Z 31008KT 4SM BKN022 10/07 A3010',
        ),
        'MVFR',
      );
      expect(
        WeatherApiService.classifyFlightCategory(
          'KRIC 202156Z 02010KT 2SM OVC008 06/05 A2985',
        ),
        'IFR',
      );
      expect(
        WeatherApiService.classifyFlightCategory(
          'KBOS 202156Z 04015KT 1/2SM FG VV002 02/02 A2970',
        ),
        'LIFR',
      );
    });
  });
}
