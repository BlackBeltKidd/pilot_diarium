import 'dart:math' as math;

class TwilightNightResult {
  /// Exact minutes where solar center is <= -6.0 deg (14 CFR 1.1 / EASA FCL.010).
  final int civilTwilightNightMin;

  /// Exact minutes where apparent sun is below horizon (<= -0.833 deg).
  final int sunsetNightMin;

  /// Total flight duration in whole minutes.
  final int totalDurationMin;

  /// True if arrival timestamp falls between 1 hr after sunset and 1 hr before
  /// sunrise at the destination airport (14 CFR 61.57(b) night landing currency).
  final bool qualifiesForNightCurrencyLanding;

  const TwilightNightResult({
    required this.civilTwilightNightMin,
    required this.sunsetNightMin,
    required this.totalDurationMin,
    required this.qualifiesForNightCurrencyLanding,
  });
}

/// Deterministic NOAA solar-position and great-circle (SLERP) civil twilight engine.
class SolarTwilight {
  static const double _degToRad = math.pi / 180.0;
  static const double _radToDeg = 180.0 / math.pi;

  /// Civil twilight threshold (center of sun 6 degrees below geometric horizon).
  static const double civilTwilightElevationDeg = -6.0;

  /// Apparent sunset/sunrise threshold (accounts for atmospheric refraction + solar radius).
  static const double apparentHorizonElevationDeg = -0.833;

  /// Computes NOAA geometric solar elevation in degrees at [latDeg], [lonDeg]
  /// for a given [utcTime].
  static double solarElevationDeg({
    required double latDeg,
    required double lonDeg,
    required DateTime utcTime,
  }) {
    final utc = utcTime.toUtc();

    // Julian Day & Julian Century from J2000.0
    final jd = (utc.millisecondsSinceEpoch / 86400000.0) + 2440587.5;
    final t = (jd - 2451545.0) / 36525.0;

    // Geometric Mean Longitude (deg) & Anomaly (deg)
    double l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360.0;
    if (l0 < 0) l0 += 360.0;
    final mDeg = 357.52911 + t * (35999.05029 - 0.0001537 * t);
    final mRad = mDeg * _degToRad;

    // Eccentricity of Earth's orbit
    final ecc = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);

    // Sun Equation of Center & Apparent Longitude
    final eqCenter =
        math.sin(mRad) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
            math.sin(2.0 * mRad) * (0.019993 - 0.000101 * t) +
            math.sin(3.0 * mRad) * 0.000289;
    final trueLong = l0 + eqCenter;
    final omegaRad = (125.04 - 1934.136 * t) * _degToRad;
    final lambdaRad =
        (trueLong - 0.00569 - 0.00478 * math.sin(omegaRad)) * _degToRad;

    // Obliquity of the Ecliptic & Solar Declination
    final meanObliqDeg = 23.0 +
        (26.0 +
                ((21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) /
                    60.0)) /
            60.0;
    final corrObliqRad =
        (meanObliqDeg + 0.00256 * math.cos(omegaRad)) * _degToRad;
    final sinDecl =
        (math.sin(corrObliqRad) * math.sin(lambdaRad)).clamp(-1.0, 1.0);
    final declRad = math.asin(sinDecl);

    // Equation of Time (minutes)
    final l0Rad = l0 * _degToRad;
    final yTan = math.tan(corrObliqRad / 2.0);
    final y = yTan * yTan;
    final eqTimeMin = 4.0 *
        _radToDeg *
        (y * math.sin(2.0 * l0Rad) -
            2.0 * ecc * math.sin(mRad) +
            4.0 * ecc * y * math.sin(mRad) * math.cos(2.0 * l0Rad) -
            0.5 * y * y * math.sin(4.0 * l0Rad) -
            1.25 * ecc * ecc * math.sin(2.0 * mRad));

    // True Solar Time & Hour Angle
    final utcMinutes = (utc.hour * 60.0) + utc.minute + (utc.second / 60.0);
    double trueSolarTime = (utcMinutes + eqTimeMin + (4.0 * lonDeg)) % 1440.0;
    if (trueSolarTime < 0) trueSolarTime += 1440.0;

    final hourAngleRad = ((trueSolarTime / 4.0) - 180.0) * _degToRad;
    final latRad = latDeg * _degToRad;

    final cosZenith = (math.sin(latRad) * math.sin(declRad) +
            math.cos(latRad) * math.cos(declRad) * math.cos(hourAngleRad))
        .clamp(-1.0, 1.0);
    final zenithDeg = math.acos(cosZenith) * _radToDeg;

    return 90.0 - zenithDeg;
  }

  /// Integrates solar elevation in 60-second steps along the great-circle track
  /// from departure to arrival between [startUtc] and [endUtc].
  static TwilightNightResult calculateGreatCircleNight({
    required double depLat,
    required double depLon,
    required double arrLat,
    required double arrLon,
    required DateTime startUtc,
    required DateTime endUtc,
  }) {
    final start = startUtc.toUtc();
    final end = endUtc.toUtc();
    final totalMin = end.difference(start).inMinutes;

    if (totalMin <= 0) {
      return TwilightNightResult(
        civilTwilightNightMin: 0,
        sunsetNightMin: 0,
        totalDurationMin: 0,
        qualifiesForNightCurrencyLanding: _isWithin6157bNightWindow(
          latDeg: arrLat,
          lonDeg: arrLon,
          utcTime: end,
        ),
      );
    }

    // Convert endpoints to 3D unit vectors for spherical linear interpolation
    final v1 = _toUnitVector(depLat, depLon);
    final v2 = _toUnitVector(arrLat, arrLon);
    final dot =
        (v1[0] * v2[0] + v1[1] * v2[1] + v1[2] * v2[2]).clamp(-1.0, 1.0);
    final omega = math.acos(dot);
    final sinOmega = math.sin(omega);
    final isLocalFlight = omega < 1e-6;

    int civilNight = 0;
    int sunsetNight = 0;

    for (int m = 0; m < totalMin; m++) {
      final fraction = (m + 0.5) / totalMin;
      final sampleUtc = start.add(Duration(seconds: (m * 60) + 30));

      double lat;
      double lon;
      if (isLocalFlight) {
        lat = depLat;
        lon = depLon;
      } else {
        final a = math.sin((1.0 - fraction) * omega) / sinOmega;
        final b = math.sin(fraction * omega) / sinOmega;
        final x = (a * v1[0]) + (b * v2[0]);
        final y = (a * v1[1]) + (b * v2[1]);
        final z = (a * v1[2]) + (b * v2[2]);
        lat = math.atan2(z, math.sqrt((x * x) + (y * y))) * _radToDeg;
        lon = math.atan2(y, x) * _radToDeg;
      }

      final elev = solarElevationDeg(
        latDeg: lat,
        lonDeg: lon,
        utcTime: sampleUtc,
      );

      if (elev <= civilTwilightElevationDeg) {
        civilNight++;
      }
      if (elev <= apparentHorizonElevationDeg) {
        sunsetNight++;
      }
    }

    final qualifiesLanding = _isWithin6157bNightWindow(
      latDeg: arrLat,
      lonDeg: arrLon,
      utcTime: end,
    );

    return TwilightNightResult(
      civilTwilightNightMin: civilNight,
      sunsetNightMin: sunsetNight,
      totalDurationMin: totalMin,
      qualifiesForNightCurrencyLanding: qualifiesLanding,
    );
  }

  /// Checks 14 CFR 61.57(b): landing occurred at least 1 hour after sunset
  /// and at least 1 hour before sunrise at the arrival airport.
  static bool _isWithin6157bNightWindow({
    required double latDeg,
    required double lonDeg,
    required DateTime utcTime,
  }) {
    final atLanding = solarElevationDeg(
      latDeg: latDeg,
      lonDeg: lonDeg,
      utcTime: utcTime,
    );
    final oneHourEarlier = solarElevationDeg(
      latDeg: latDeg,
      lonDeg: lonDeg,
      utcTime: utcTime.subtract(const Duration(hours: 1)),
    );
    final oneHourLater = solarElevationDeg(
      latDeg: latDeg,
      lonDeg: lonDeg,
      utcTime: utcTime.add(const Duration(hours: 1)),
    );

    return atLanding <= apparentHorizonElevationDeg &&
        oneHourEarlier <= apparentHorizonElevationDeg &&
        oneHourLater <= apparentHorizonElevationDeg;
  }

  static List<double> _toUnitVector(double latDeg, double lonDeg) {
    final lat = latDeg * _degToRad;
    final lon = lonDeg * _degToRad;
    final cosLat = math.cos(lat);
    return [
      cosLat * math.cos(lon),
      cosLat * math.sin(lon),
      math.sin(lat),
    ];
  }
}
