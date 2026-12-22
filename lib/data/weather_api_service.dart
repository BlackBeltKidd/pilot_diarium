import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class WeatherSnapshotData {
  final String stationIcao;
  final DateTime observedUtc;
  final String? rawMetar;
  final String? rawTaf;
  final String? flightCategory;
  final String source;

  const WeatherSnapshotData({
    required this.stationIcao,
    required this.observedUtc,
    this.rawMetar,
    this.rawTaf,
    this.flightCategory,
    required this.source,
  });
}

class WeatherApiService {
  static const String _awcMetarUrl =
      'https://aviationweather.gov/api/data/metar';
  static const String _awcTafUrl = 'https://aviationweather.gov/api/data/taf';
  static const String _iemAsosUrl =
      'https://mesonet.agron.iastate.edu/cgi-bin/request/asos.py';
  static const Map<String, String> _headers = {
    'User-Agent': 'PilotDiarium/2.0 (Flutter; Aviation Logbook)',
    'Accept': 'application/json',
  };

  static String normalizeStationIcao(String airportCode) {
    String safe = airportCode.trim().toUpperCase();
    if (safe.length == 3 && RegExp(r'^[A-Z]{3}$').hasMatch(safe)) {
      safe = 'K$safe';
    }
    return safe;
  }

  /// Converts a date + TimeOfDay into exact UTC.
  /// Set [isUtc] to true for Zulu block/duty times so local timezone offsets
  /// never shift historical weather lookups.
  static DateTime toTargetUtc(
    DateTime targetDate,
    TimeOfDay targetTime, {
    bool isUtc = true,
  }) {
    final DateTime raw = isUtc
        ? DateTime.utc(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            targetTime.hour,
            targetTime.minute,
          )
        : DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            targetTime.hour,
            targetTime.minute,
          ).toUtc();

    final nowUtc = DateTime.now().toUtc();
    return raw.isAfter(nowUtc) ? nowUtc : raw;
  }

  /// Backward-compatible wrapper using exact UTC conversion.
  static Future<String?> getHistoricalMetar(
    String airportCode,
    DateTime targetDate,
    TimeOfDay targetTime, {
    bool isUtc = true,
  }) async {
    final targetUtc = toTargetUtc(targetDate, targetTime, isUtc: isUtc);
    return getHistoricalMetarUtc(airportCode, targetUtc);
  }

  /// Fetches historical METAR at [targetUtc]:
  /// 1. AviationWeather.gov v4.0 for recent flights (<= 14 days).
  /// 2. Automatic Iowa Environmental Mesonet (IEM) ASOS archive fallback for older dates.
  static Future<String?> getHistoricalMetarUtc(
    String airportCode,
    DateTime targetUtc,
  ) async {
    if (airportCode.trim().length < 3) return null;
    final icao = normalizeStationIcao(airportCode);
    final nowUtc = DateTime.now().toUtc();
    final safeUtc =
        targetUtc.toUtc().isAfter(nowUtc) ? nowUtc : targetUtc.toUtc();
    final ageDays = nowUtc.difference(safeUtc).inDays;

    // 1. Recent flights: try AviationWeather.gov first
    if (ageDays <= 14) {
      final awc = await _fetchAwcMetar(icao, safeUtc);
      if (awc != null && awc.isNotEmpty) return awc;
    }

    // 2. Archive fallback (or > 14 days): Iowa Environmental Mesonet (IEM)
    final iem = await _fetchIemArchiveMetar(icao, safeUtc);
    if (iem != null && iem.isNotEmpty) return iem;

    return null;
  }

  static Future<String?> getHistoricalTaf(
    String airportCode,
    DateTime targetDate,
    TimeOfDay targetTime, {
    bool isUtc = true,
  }) async {
    final targetUtc = toTargetUtc(targetDate, targetTime, isUtc: isUtc);
    return getHistoricalTafUtc(airportCode, targetUtc);
  }

  static Future<String?> getHistoricalTafUtc(
    String airportCode,
    DateTime targetUtc,
  ) async {
    if (airportCode.trim().length < 3) return null;
    final icao = normalizeStationIcao(airportCode);
    final nowUtc = DateTime.now().toUtc();
    final safeUtc =
        targetUtc.toUtc().isAfter(nowUtc) ? nowUtc : targetUtc.toUtc();

    // AviationWeather.gov TAF archive covers ~14 days
    if (nowUtc.difference(safeUtc).inDays > 14) return null;

    try {
      final dateParam = _formatAwcDate(safeUtc);
      var url = Uri.parse('$_awcTafUrl?ids=$icao&format=json&date=$dateParam');
      var response = await http
          .get(url, headers: _headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 400) {
        url = Uri.parse('$_awcTafUrl?ids=$icao&format=json');
        response = await http
            .get(url, headers: _headers)
            .timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded[0]['rawTAF'] != null) {
          return decoded[0]['rawTAF'].toString().trim();
        } else if (decoded is Map && decoded['rawTAF'] != null) {
          return decoded['rawTAF'].toString().trim();
        }
      }
      return null;
    } catch (e) {
      debugPrint('TAF API Error ($icao): $e');
      return null;
    }
  }

  /// Fetches both METAR and TAF together for structured archival.
  static Future<WeatherSnapshotData?> fetchStructuredSnapshot(
    String airportCode,
    DateTime targetUtc,
  ) async {
    if (airportCode.trim().length < 3) return null;
    final icao = normalizeStationIcao(airportCode);
    final metar = await getHistoricalMetarUtc(icao, targetUtc);
    final taf = await getHistoricalTafUtc(icao, targetUtc);
    if (metar == null && taf == null) return null;

    final ageDays = DateTime.now().toUtc().difference(targetUtc.toUtc()).inDays;
    return WeatherSnapshotData(
      stationIcao: icao,
      observedUtc: targetUtc.toUtc(),
      rawMetar: metar,
      rawTaf: taf,
      flightCategory: metar != null ? classifyFlightCategory(metar) : null,
      source: ageDays > 14 ? 'IEM_ASOS' : 'AWC_V4',
    );
  }

  /// Classifies standard FAA flight category (VFR/MVFR/IFR/LIFR) from raw METAR.
  static String? classifyFlightCategory(String rawMetar) {
    final upper = rawMetar.toUpperCase();

    // Parse visibility in statute miles (e.g., "10SM", "3SM", "1/2SM", "1 1/2SM")
    double? visSm;
    final fracMatch = RegExp(r'\b(\d+)\s+(\d+)/(\d+)SM\b').firstMatch(upper);
    final simpleFrac = RegExp(r'\b(\d+)/(\d+)SM\b').firstMatch(upper);
    final wholeVis = RegExp(r'\bP?(\d+)SM\b').firstMatch(upper);

    if (fracMatch != null) {
      final w = double.parse(fracMatch.group(1)!);
      final n = double.parse(fracMatch.group(2)!);
      final d = double.parse(fracMatch.group(3)!);
      if (d > 0) visSm = w + (n / d);
    } else if (simpleFrac != null) {
      final n = double.parse(simpleFrac.group(1)!);
      final d = double.parse(simpleFrac.group(2)!);
      if (d > 0) visSm = n / d;
    } else if (wholeVis != null) {
      visSm = double.tryParse(wholeVis.group(1)!);
    }

    // Parse lowest BKN/OVC/VV ceiling in feet AGL
    int? ceilingFt;
    for (final match in RegExp(r'\b(BKN|OVC|VV)(\d{3})\b').allMatches(upper)) {
      final hundreds = int.tryParse(match.group(2)!);
      if (hundreds != null) {
        final ft = hundreds * 100;
        if (ceilingFt == null || ft < ceilingFt) {
          ceilingFt = ft;
        }
      }
    }

    if (visSm == null && ceilingFt == null) return null;

    if ((ceilingFt != null && ceilingFt < 500) ||
        (visSm != null && visSm < 1.0)) {
      return 'LIFR';
    }
    if ((ceilingFt != null && ceilingFt < 1000) ||
        (visSm != null && visSm < 3.0)) {
      return 'IFR';
    }
    if ((ceilingFt != null && ceilingFt <= 3000) ||
        (visSm != null && visSm <= 5.0)) {
      return 'MVFR';
    }
    return 'VFR';
  }

  /// Pure parser for IEM ASOS CSV responses so it can be unit-tested offline.
  static String? pickClosestIemMetar(String csvBody, DateTime targetUtc) {
    final lines = csvBody.split(RegExp(r'\r\n|\r|\n'));
    if (lines.length < 2) return null;

    String? bestMetar;
    int bestDiffSec = 1 << 30;
    final target = targetUtc.toUtc();

    for (int i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final firstComma = line.indexOf(',');
      if (firstComma == -1) continue;
      final secondComma = line.indexOf(',', firstComma + 1);
      if (secondComma == -1) continue;

      final validRaw = line.substring(firstComma + 1, secondComma).trim();
      final metarRaw = line.substring(secondComma + 1).trim();
      if (metarRaw.isEmpty || metarRaw == 'M') continue;

      final obsTime = DateTime.tryParse('${validRaw.replaceFirst(' ', 'T')}Z');
      if (obsTime == null) continue;

      final diff = (obsTime.difference(target).inSeconds).abs();
      if (diff < bestDiffSec) {
        bestDiffSec = diff;
        bestMetar = metarRaw;
      }
    }

    return bestMetar;
  }

  static Future<String?> _fetchAwcMetar(String icao, DateTime targetUtc) async {
    try {
      final dateParam = _formatAwcDate(targetUtc);
      var url =
          Uri.parse('$_awcMetarUrl?ids=$icao&format=json&date=$dateParam');
      var response = await http
          .get(url, headers: _headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 400) {
        url = Uri.parse('$_awcMetarUrl?ids=$icao&format=json');
        response = await http
            .get(url, headers: _headers)
            .timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded[0]['rawOb'] != null) {
          return decoded[0]['rawOb'].toString().trim();
        } else if (decoded is Map && decoded['rawOb'] != null) {
          return decoded['rawOb'].toString().trim();
        }
      }
      return null;
    } catch (e) {
      debugPrint('AWC METAR Error ($icao): $e');
      return null;
    }
  }

  static Future<String?> _fetchIemArchiveMetar(
    String icao,
    DateTime targetUtc,
  ) async {
    // IEM uses 3-letter IDs for contiguous US K-stations (e.g., KMIA -> MIA),
    // and 4-letter ICAO for Puerto Rico/Caribbean/International (e.g., TJSJ, TNCM).
    final candidates = <String>[];
    if (icao.length == 4 && icao.startsWith('K')) {
      candidates.add(icao.substring(1));
      candidates.add(icao);
    } else {
      candidates.add(icao);
    }

    final windowStart = targetUtc.subtract(const Duration(hours: 2));
    final windowEnd = targetUtc.add(const Duration(hours: 2));

    for (final station in candidates) {
      try {
        final uri = Uri.parse(_iemAsosUrl).replace(
          queryParameters: {
            'station': station,
            'data': 'metar',
            'year1': windowStart.year.toString(),
            'month1': windowStart.month.toString(),
            'day1': windowStart.day.toString(),
            'hour1': windowStart.hour.toString(),
            'year2': windowEnd.year.toString(),
            'month2': windowEnd.month.toString(),
            'day2': windowEnd.day.toString(),
            'hour2': windowEnd.hour.toString(),
            'tz': 'Etc/UTC',
            'format': 'onlycomma',
            'latlon': 'no',
            'elev': 'no',
            'missing': 'M',
            'trace': 'T',
            'direct': 'no',
          },
        );

        final response = await http.get(uri, headers: {
          'User-Agent': _headers['User-Agent']!
        }).timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final picked = pickClosestIemMetar(response.body, targetUtc);
          if (picked != null && picked.isNotEmpty) {
            return picked;
          }
        }
      } catch (e) {
        debugPrint('IEM Archive Error ($station): $e');
      }
    }
    return null;
  }

  static String _formatAwcDate(DateTime zuluTime) {
    final z = zuluTime.toUtc();
    return '${z.year}'
        '${z.month.toString().padLeft(2, '0')}'
        '${z.day.toString().padLeft(2, '0')}_'
        '${z.hour.toString().padLeft(2, '0')}'
        '${z.minute.toString().padLeft(2, '0')}Z';
  }
}
