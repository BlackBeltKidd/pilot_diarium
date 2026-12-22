import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/importers/track_log_parser.dart';

void main() {
  group('Phase 5B: Garmin G1000, GPX & KML Track Parser', () {
    test('Parses Garmin G1000 CSV and converts local time via UTCOfst', () {
      const g1000Csv = '''
#airframe_info, log_version="1.00", airframe_name="Cessna 172S"
#yyyy-mm-dd, hh:mm:ss, hh:mm, ident, degrees, degrees, ft msl, kt, kt, deg, deg
Lcl Date, Lcl Time, UTCOfst, AtvWpt, Latitude, Longitude, AltMSL, IAS, GndSpd, Pitch, Roll
2026-12-20, 17:00:00, -04:00, TJSJ, 18.4394, -66.0018, 12, 55, 60, 5.2, 0.0
2026-12-20, 17:30:00, -04:00, TJBQ, 18.4949, -67.1294, 4500, 112, 118, 1.0, -2.5
''';

      final parsed = TrackLogParser.parse(g1000Csv, fileName: 'log_261220.csv');

      expect(parsed.format, TrackSourceFormat.garminG1000Csv);
      expect(parsed.points.length, 2);
      // 17:00 AST (-04:00) -> 21:00Z
      expect(
          parsed.points.first.timestampUtc, DateTime.utc(2026, 12, 20, 21, 0));
      expect(parsed.durationMin, 30);
      expect(parsed.maxAltitudeFt, 4500);
      expect(parsed.maxGroundSpeedKt, 118);
      expect(parsed.totalDistanceNm, inInclusiveRange(60.0, 68.0));
      expect(parsed.points.first.pitchDeg, 5.2);
    });

    test(
        'Parses GPX track, converts elevation meters to feet, and derives speed',
        () {
      const gpx = '''
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1">
  <trk><trkseg>
    <trkpt lat="18.4394" lon="-66.0018">
      <ele>304.8</ele>
      <time>2026-12-20T21:00:00Z</time>
    </trkpt>
    <trkpt lat="18.4394" lon="-65.5018">
      <ele>1524.0</ele>
      <time>2026-12-20T21:15:00Z</time>
    </trkpt>
  </trkseg></trk>
</gpx>
''';

      final parsed = TrackLogParser.parse(gpx, fileName: 'flight.gpx');

      expect(parsed.format, TrackSourceFormat.gpx);
      expect(parsed.points.length, 2);
      expect(parsed.points.first.altMslFt, closeTo(1000.0, 1.0));
      expect(parsed.maxAltitudeFt, closeTo(5000.0, 2.0));
      expect(parsed.durationMin, 15);
      expect(parsed.points.last.groundSpeedKt, greaterThan(100));
    });

    test('Parses KML <gx:Track> and round-trips compact JSON storage', () {
      const kml = '''
<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns:gx="http://www.google.com/kml/ext/2.2">
  <Document><Placemark><gx:Track>
    <when>2026-12-20T20:00:00Z</when>
    <when>2026-12-20T20:10:00Z</when>
    <gx:coord>-66.0982 18.4566 10</gx:coord>
    <gx:coord>-65.3047 18.3118 914.4</gx:coord>
  </gx:Track></Placemark></Document>
</kml>
''';

      final parsed = TrackLogParser.parse(kml, fileName: 'culebra.kml');

      expect(parsed.format, TrackSourceFormat.kml);
      expect(parsed.points.length, 2);
      expect(parsed.maxAltitudeFt, closeTo(3000.0, 2.0));

      final encoded = parsed.encodePointsJson(maxPoints: 100);
      final decoded = ParsedFlightTrack.decodePointsJson(encoded);
      expect(decoded.length, 2);
      expect(decoded.last.lat, closeTo(18.3118, 0.0001));
    });

    test('Downsamples dense tracks while preserving first and last point', () {
      final dense = List.generate(
        1000,
        (i) => TrackPoint(lat: 18.0 + (i * 0.001), lon: -66.0),
      );
      final compact = TrackLogParser.downsample(dense, maxPoints: 200);

      expect(compact.length, 200);
      expect(compact.first.lat, dense.first.lat);
      expect(compact.last.lat, dense.last.lat);
    });
  });
}
