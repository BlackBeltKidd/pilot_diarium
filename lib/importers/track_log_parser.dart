import 'dart:convert';
import 'dart:math' as math;

typedef JsonRow = Map<String, dynamic>;

enum TrackSourceFormat {
  garminG1000Csv,
  foreFlightCsv,
  gpx,
  kml,
  unknown,
}

extension TrackSourceFormatLabel on TrackSourceFormat {
  String get label {
    switch (this) {
      case TrackSourceFormat.garminG1000Csv:
        return 'Garmin G1000 / G3X';
      case TrackSourceFormat.foreFlightCsv:
        return 'ForeFlight Track CSV';
      case TrackSourceFormat.gpx:
        return 'GPX Track';
      case TrackSourceFormat.kml:
        return 'KML Track';
      case TrackSourceFormat.unknown:
        return 'Flight Track';
    }
  }
}

class TrackPoint {
  final double lat;
  final double lon;
  final double? altMslFt;
  final double? groundSpeedKt;
  final double? courseDeg;
  final double? pitchDeg;
  final double? rollDeg;
  final DateTime? timestampUtc;

  const TrackPoint({
    required this.lat,
    required this.lon,
    this.altMslFt,
    this.groundSpeedKt,
    this.courseDeg,
    this.pitchDeg,
    this.rollDeg,
    this.timestampUtc,
  });

  JsonRow toJson() => {
        'lat': double.parse(lat.toStringAsFixed(6)),
        'lon': double.parse(lon.toStringAsFixed(6)),
        if (altMslFt != null) 'alt': altMslFt!.round(),
        if (groundSpeedKt != null) 'gs': groundSpeedKt!.round(),
        if (courseDeg != null) 'crs': courseDeg!.round(),
        if (pitchDeg != null) 'pt': double.parse(pitchDeg!.toStringAsFixed(1)),
        if (rollDeg != null) 'rl': double.parse(rollDeg!.toStringAsFixed(1)),
        if (timestampUtc != null)
          't': timestampUtc!.toUtc().millisecondsSinceEpoch,
      };

  factory TrackPoint.fromJson(JsonRow json) {
    final tMs = json['t'];
    return TrackPoint(
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      altMslFt: (json['alt'] as num?)?.toDouble(),
      groundSpeedKt: (json['gs'] as num?)?.toDouble(),
      courseDeg: (json['crs'] as num?)?.toDouble(),
      pitchDeg: (json['pt'] as num?)?.toDouble(),
      rollDeg: (json['rl'] as num?)?.toDouble(),
      timestampUtc: tMs is num
          ? DateTime.fromMillisecondsSinceEpoch(tMs.toInt(), isUtc: true)
          : null,
    );
  }
}

class ParsedFlightTrack {
  final TrackSourceFormat format;
  final String? fileName;
  final List<TrackPoint> points;
  final double totalDistanceNm;
  final double maxAltitudeFt;
  final double maxGroundSpeedKt;
  final int durationMin;
  final DateTime? startUtc;
  final DateTime? endUtc;
  final String? warningNote;

  const ParsedFlightTrack({
    required this.format,
    this.fileName,
    required this.points,
    required this.totalDistanceNm,
    required this.maxAltitudeFt,
    required this.maxGroundSpeedKt,
    required this.durationMin,
    this.startUtc,
    this.endUtc,
    this.warningNote,
  });

  String encodePointsJson({int maxPoints = 500}) {
    final compact = TrackLogParser.downsample(points, maxPoints: maxPoints);
    return jsonEncode(compact.map((p) => p.toJson()).toList());
  }

  static List<TrackPoint> decodePointsJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) return const [];
    final List<TrackPoint> out = [];
    for (final item in decoded) {
      if (item is Map) {
        out.add(TrackPoint.fromJson(JsonRow.from(item)));
      }
    }
    return out;
  }
}

class TrackLogParser {
  static const double _metersToFeet = 3.2808399;
  static const double _earthRadiusNm = 3440.065;

  /// Auto-detects format and parses Garmin G1000/G3X CSV, ForeFlight CSV, GPX, or KML.
  static ParsedFlightTrack parse(String rawText, {String? fileName}) {
    final clean =
        rawText.replaceAll('\uFEFF', '').replaceAll('\x00', '').trim();
    final lowerName = (fileName ?? '').toLowerCase();
    final lowerHead =
        clean.substring(0, math.min(clean.length, 600)).toLowerCase();

    TrackSourceFormat format;
    List<TrackPoint> rawPoints;
    String? warning;

    if (lowerName.endsWith('.gpx') || lowerHead.contains('<gpx')) {
      format = TrackSourceFormat.gpx;
      rawPoints = _parseGpx(clean);
    } else if (lowerName.endsWith('.kml') || lowerHead.contains('<kml')) {
      format = TrackSourceFormat.kml;
      rawPoints = _parseKml(clean);
    } else if (lowerHead.contains('lcl date') ||
        lowerHead.contains('utcofst') ||
        lowerHead.contains('#airframe_info')) {
      format = TrackSourceFormat.garminG1000Csv;
      final res = _parseGarminG1000Csv(clean);
      rawPoints = res.points;
      warning = res.warning;
    } else {
      format = TrackSourceFormat.foreFlightCsv;
      rawPoints = _parseGenericTrackCsv(clean);
    }

    final enriched = _enrichCourseAndSpeed(rawPoints);
    return _buildSummary(
      format: format,
      fileName: fileName,
      points: enriched,
      warningNote: warning,
    );
  }

  /// Evenly downsamples high-frequency (1 Hz) tracks while always preserving
  /// the exact first and last points.
  static List<TrackPoint> downsample(
    List<TrackPoint> points, {
    int maxPoints = 500,
  }) {
    if (points.length <= maxPoints || maxPoints < 2) return points;
    final List<TrackPoint> out = [];
    final step = (points.length - 1) / (maxPoints - 1);
    for (int i = 0; i < maxPoints - 1; i++) {
      out.add(points[(i * step).round()]);
    }
    out.add(points.last);
    return out;
  }

  /// Great-circle distance in nautical miles between two lat/lon points.
  static double haversineNm(
    double lat1Deg,
    double lon1Deg,
    double lat2Deg,
    double lon2Deg,
  ) {
    final lat1 = lat1Deg * math.pi / 180.0;
    final lon1 = lon1Deg * math.pi / 180.0;
    final lat2 = lat2Deg * math.pi / 180.0;
    final lon2 = lon2Deg * math.pi / 180.0;

    final dLat = lat2 - lat1;
    final dLon = lon2 - lon1;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1.0 - a)));
    return _earthRadiusNm * c;
  }

  /// Initial true bearing in degrees (0-359.9) between two lat/lon points.
  static double bearingDeg(
    double lat1Deg,
    double lon1Deg,
    double lat2Deg,
    double lon2Deg,
  ) {
    final lat1 = lat1Deg * math.pi / 180.0;
    final lat2 = lat2Deg * math.pi / 180.0;
    final dLon = (lon2Deg - lon1Deg) * math.pi / 180.0;

    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final deg = (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
    return deg;
  }

  // =======================================================
  // 1. GARMIN G1000 / G3X CSV PARSER
  // =======================================================

  static _GarminParseResult _parseGarminG1000Csv(String rawText) {
    final lines = rawText.split(RegExp(r'\r\n|\r|\n'));
    int headerIdx = -1;
    List<String> headers = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final cols = line
          .split(',')
          .map((c) => c.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))
          .toList();
      if (cols.contains('latitude') && cols.contains('longitude')) {
        headerIdx = i;
        headers = cols;
        break;
      }
    }

    if (headerIdx == -1) {
      return const _GarminParseResult(points: [], warning: null);
    }

    int col(List<String> candidates) {
      for (final c in candidates) {
        final idx = headers.indexOf(c);
        if (idx != -1) return idx;
      }
      return -1;
    }

    final dateIdx = col(['lcldate', 'date']);
    final timeIdx = col(['lcltime', 'time']);
    final utcOfstIdx = col(['utcofst', 'utcoffset']);
    final latIdx = col(['latitude', 'lat']);
    final lonIdx = col(['longitude', 'lon']);
    final altIdx = col(['altmsl', 'altgps', 'altitude']);
    final gsIdx = col(['gndspd', 'groundspeed', 'ias', 'speed']);
    final trkIdx = col(['trk', 'hdg', 'course']);
    final pitchIdx = col(['pitch']);
    final rollIdx = col(['roll']);

    final List<TrackPoint> points = [];
    bool missingUtcOffset = utcOfstIdx == -1;

    for (int i = headerIdx + 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final cols = line.split(',');
      if (cols.length <= math.max(latIdx, lonIdx)) continue;

      final lat = _tryDouble(cols[latIdx]);
      final lon = _tryDouble(cols[lonIdx]);
      if (!_isValidCoord(lat, lon)) continue;

      DateTime? utcTime;
      if (dateIdx != -1 &&
          timeIdx != -1 &&
          cols.length > math.max(dateIdx, timeIdx)) {
        final dStr = cols[dateIdx].trim();
        final tStr = cols[timeIdx].trim();
        final localNaive = DateTime.tryParse('${dStr}T${tStr}Z');
        if (localNaive != null) {
          int offsetMin = 0;
          if (utcOfstIdx != -1 && cols.length > utcOfstIdx) {
            final parsedOffset = _parseUtcOffsetMinutes(cols[utcOfstIdx]);
            if (parsedOffset != null) {
              offsetMin = parsedOffset;
            } else {
              missingUtcOffset = true;
            }
          }
          // UTC = Local - UTCOfst (e.g., 17:00 AST (-04:00) -> 21:00Z)
          utcTime = localNaive.subtract(Duration(minutes: offsetMin));
        }
      }

      points.add(
        TrackPoint(
          lat: lat!,
          lon: lon!,
          altMslFt: (altIdx != -1 && cols.length > altIdx)
              ? _tryDouble(cols[altIdx])
              : null,
          groundSpeedKt: (gsIdx != -1 && cols.length > gsIdx)
              ? _tryDouble(cols[gsIdx])
              : null,
          courseDeg: (trkIdx != -1 && cols.length > trkIdx)
              ? _tryDouble(cols[trkIdx])
              : null,
          pitchDeg: (pitchIdx != -1 && cols.length > pitchIdx)
              ? _tryDouble(cols[pitchIdx])
              : null,
          rollDeg: (rollIdx != -1 && cols.length > rollIdx)
              ? _tryDouble(cols[rollIdx])
              : null,
          timestampUtc: utcTime,
        ),
      );
    }

    return _GarminParseResult(
      points: points,
      warning: missingUtcOffset
          ? 'Garmin UTCOfst missing on some rows—verify avionics UTC offset.'
          : null,
    );
  }

  // =======================================================
  // 2. FOREFLIGHT / GENERIC TRACK CSV PARSER
  // =======================================================

  static List<TrackPoint> _parseGenericTrackCsv(String rawText) {
    final lines = rawText.split(RegExp(r'\r\n|\r|\n'));
    int headerIdx = -1;
    List<String> headers = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cols = line
          .split(',')
          .map((c) => c.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))
          .toList();
      if ((cols.contains('latitude') || cols.contains('lat')) &&
          (cols.contains('longitude') || cols.contains('lon'))) {
        headerIdx = i;
        headers = cols;
        break;
      }
    }

    if (headerIdx == -1) return const [];

    int col(List<String> names) {
      for (final n in names) {
        final idx = headers.indexOf(n);
        if (idx != -1) return idx;
      }
      return -1;
    }

    final tsIdx = col(['timestamp', 'time', 'utc', 'datetime']);
    final latIdx = col(['latitude', 'lat']);
    final lonIdx = col(['longitude', 'lon']);
    final altIdx = col(['altitude', 'altmsl', 'alt', 'elevation']);
    final spdIdx = col(['speed', 'groundspeed', 'gndspd', 'gs']);
    final crsIdx = col(['course', 'track', 'trk', 'heading']);

    final List<TrackPoint> points = [];

    for (int i = headerIdx + 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cols = line.split(',');
      if (cols.length <= math.max(latIdx, lonIdx)) continue;

      final lat = _tryDouble(cols[latIdx]);
      final lon = _tryDouble(cols[lonIdx]);
      if (!_isValidCoord(lat, lon)) continue;

      DateTime? ts;
      if (tsIdx != -1 && cols.length > tsIdx) {
        ts = _parseTimestamp(cols[tsIdx]);
      }

      points.add(
        TrackPoint(
          lat: lat!,
          lon: lon!,
          altMslFt: (altIdx != -1 && cols.length > altIdx)
              ? _tryDouble(cols[altIdx])
              : null,
          groundSpeedKt: (spdIdx != -1 && cols.length > spdIdx)
              ? _tryDouble(cols[spdIdx])
              : null,
          courseDeg: (crsIdx != -1 && cols.length > crsIdx)
              ? _tryDouble(cols[crsIdx])
              : null,
          timestampUtc: ts,
        ),
      );
    }

    return points;
  }

  // =======================================================
  // 3. GPX PARSER
  // =======================================================

  static List<TrackPoint> _parseGpx(String xml) {
    final List<TrackPoint> points = [];
    final ptRegex = RegExp(
      r'<(?:trkpt|rtept)\b([^>]*?)(?:/>|>([\s\S]*?)</(?:trkpt|rtept)>)',
      caseSensitive: false,
    );
    final latRegex = RegExp(r'''lat\s*=\s*["']([-+]?\d+(?:\.\d+)?)["']''',
        caseSensitive: false);
    final lonRegex = RegExp(r'''lon\s*=\s*["']([-+]?\d+(?:\.\d+)?)["']''',
        caseSensitive: false);
    final eleRegex = RegExp(r'<ele>\s*([^<]+?)\s*</ele>', caseSensitive: false);
    final timeRegex =
        RegExp(r'<time>\s*([^<]+?)\s*</time>', caseSensitive: false);
    final speedRegex =
        RegExp(r'<speed>\s*([^<]+?)\s*</speed>', caseSensitive: false);
    final courseRegex =
        RegExp(r'<course>\s*([^<]+?)\s*</course>', caseSensitive: false);

    for (final m in ptRegex.allMatches(xml)) {
      final attrs = m.group(1) ?? '';
      final body = m.group(2) ?? '';

      final lat = double.tryParse(latRegex.firstMatch(attrs)?.group(1) ?? '');
      final lon = double.tryParse(lonRegex.firstMatch(attrs)?.group(1) ?? '');
      if (!_isValidCoord(lat, lon)) continue;

      final eleMeters = _tryDouble(eleRegex.firstMatch(body)?.group(1));
      final altFt = eleMeters != null ? eleMeters * _metersToFeet : null;
      final ts = _parseTimestamp(timeRegex.firstMatch(body)?.group(1) ?? '');
      final speedMs = _tryDouble(speedRegex.firstMatch(body)?.group(1));
      final speedKt = speedMs != null ? speedMs * 1.9438445 : null;
      final course = _tryDouble(courseRegex.firstMatch(body)?.group(1));

      points.add(
        TrackPoint(
          lat: lat!,
          lon: lon!,
          altMslFt: altFt,
          groundSpeedKt: speedKt,
          courseDeg: course,
          timestampUtc: ts,
        ),
      );
    }

    return points;
  }

  // =======================================================
  // 4. KML PARSER (<gx:Track> & <coordinates>)
  // =======================================================

  static List<TrackPoint> _parseKml(String xml) {
    final List<TrackPoint> points = [];

    // 1. Prefer ForeFlight / Google Earth <gx:Track> with paired <when> & <gx:coord>
    final gxTrackRegex =
        RegExp(r'<gx:Track[^>]*>([\s\S]*?)</gx:Track>', caseSensitive: false);
    final whenRegex =
        RegExp(r'<when>\s*([^<]+?)\s*</when>', caseSensitive: false);
    final gxCoordRegex =
        RegExp(r'<gx:coord>\s*([^<]+?)\s*</gx:coord>', caseSensitive: false);

    for (final trackMatch in gxTrackRegex.allMatches(xml)) {
      final body = trackMatch.group(1) ?? '';
      final whens = whenRegex
          .allMatches(body)
          .map((m) => _parseTimestamp(m.group(1) ?? ''))
          .toList();
      final coords = gxCoordRegex.allMatches(body).toList();

      for (int i = 0; i < coords.length; i++) {
        final parts = (coords[i].group(1) ?? '').trim().split(RegExp(r'\s+'));
        if (parts.length < 2) continue;
        final lon = double.tryParse(parts[0]);
        final lat = double.tryParse(parts[1]);
        if (!_isValidCoord(lat, lon)) continue;

        final altMeters = parts.length >= 3 ? double.tryParse(parts[2]) : null;
        points.add(
          TrackPoint(
            lat: lat!,
            lon: lon!,
            altMslFt: altMeters != null ? altMeters * _metersToFeet : null,
            timestampUtc: i < whens.length ? whens[i] : null,
          ),
        );
      }
    }

    if (points.isNotEmpty) return points;

    // 2. Fallback to standard KML <coordinates>lon,lat,alt ...</coordinates>
    final coordsRegex = RegExp(
      r'<coordinates[^>]*>([\s\S]*?)</coordinates>',
      caseSensitive: false,
    );
    for (final block in coordsRegex.allMatches(xml)) {
      final tuples = (block.group(1) ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty);
      for (final tuple in tuples) {
        final parts = tuple.split(',');
        if (parts.length < 2) continue;
        final lon = double.tryParse(parts[0]);
        final lat = double.tryParse(parts[1]);
        if (!_isValidCoord(lat, lon)) continue;
        final altMeters = parts.length >= 3 ? double.tryParse(parts[2]) : null;
        points.add(
          TrackPoint(
            lat: lat!,
            lon: lon!,
            altMslFt: altMeters != null ? altMeters * _metersToFeet : null,
          ),
        );
      }
    }

    return points;
  }

  // =======================================================
  // SUMMARY & HELPERS
  // =======================================================

  static List<TrackPoint> _enrichCourseAndSpeed(List<TrackPoint> raw) {
    if (raw.length < 2) return raw;
    final List<TrackPoint> out = [];

    for (int i = 0; i < raw.length; i++) {
      final cur = raw[i];
      double? gs = cur.groundSpeedKt;
      double? crs = cur.courseDeg;

      if (i > 0) {
        final prev = raw[i - 1];
        final distNm = haversineNm(prev.lat, prev.lon, cur.lat, cur.lon);
        if (crs == null && distNm > 0.001) {
          crs = bearingDeg(prev.lat, prev.lon, cur.lat, cur.lon);
        }
        if (gs == null &&
            prev.timestampUtc != null &&
            cur.timestampUtc != null) {
          final dtSec =
              cur.timestampUtc!.difference(prev.timestampUtc!).inMilliseconds /
                  1000.0;
          if (dtSec >= 0.5) {
            final calcKt = (distNm / dtSec) * 3600.0;
            if (calcKt <= 700.0) gs = calcKt;
          }
        }
      }

      out.add(
        TrackPoint(
          lat: cur.lat,
          lon: cur.lon,
          altMslFt: cur.altMslFt,
          groundSpeedKt: gs,
          courseDeg: crs,
          pitchDeg: cur.pitchDeg,
          rollDeg: cur.rollDeg,
          timestampUtc: cur.timestampUtc,
        ),
      );
    }
    return out;
  }

  static ParsedFlightTrack _buildSummary({
    required TrackSourceFormat format,
    String? fileName,
    required List<TrackPoint> points,
    String? warningNote,
  }) {
    double distNm = 0.0;
    double maxAlt = 0.0;
    double maxGs = 0.0;
    DateTime? startUtc;
    DateTime? endUtc;

    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      if (i > 0) {
        final prev = points[i - 1];
        distNm += haversineNm(prev.lat, prev.lon, p.lat, p.lon);
      }
      if (p.altMslFt != null && p.altMslFt! > maxAlt) {
        maxAlt = p.altMslFt!;
      }
      if (p.groundSpeedKt != null && p.groundSpeedKt! > maxGs) {
        maxGs = p.groundSpeedKt!;
      }
      if (p.timestampUtc != null) {
        startUtc ??= p.timestampUtc;
        endUtc = p.timestampUtc;
      }
    }

    final durationMin = (startUtc != null && endUtc != null)
        ? math.max(0, endUtc.difference(startUtc).inMinutes)
        : 0;

    return ParsedFlightTrack(
      format: format,
      fileName: fileName,
      points: points,
      totalDistanceNm: distNm,
      maxAltitudeFt: maxAlt,
      maxGroundSpeedKt: maxGs,
      durationMin: durationMin,
      startUtc: startUtc,
      endUtc: endUtc,
      warningNote: warningNote,
    );
  }

  static bool _isValidCoord(double? lat, double? lon) {
    if (lat == null || lon == null) return false;
    if (lat.isNaN || lon.isNaN) return false;
    if (lat.abs() > 90.0 || lon.abs() > 180.0) return false;
    if (lat == 0.0 && lon == 0.0) return false;
    return true;
  }

  static double? _tryDouble(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static int? _parseUtcOffsetMinutes(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    final match =
        RegExp(r'^([+-]?)(\d{1,2})(?::?(\d{2}))?$').firstMatch(cleaned);
    if (match == null) return null;
    final sign = match.group(1) == '-' ? -1 : 1;
    final hours = int.parse(match.group(2)!);
    final mins = match.group(3) != null ? int.parse(match.group(3)!) : 0;
    return sign * ((hours * 60) + mins);
  }

  static DateTime? _parseTimestamp(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    // Unix epoch seconds (used by ForeFlight Track Log CSV)
    final epoch = double.tryParse(cleaned);
    if (epoch != null && epoch > 1000000000) {
      return DateTime.fromMillisecondsSinceEpoch(
        (epoch * 1000).round(),
        isUtc: true,
      );
    }

    final iso = DateTime.tryParse(cleaned);
    return iso?.toUtc();
  }
}

class _GarminParseResult {
  final List<TrackPoint> points;
  final String? warning;

  const _GarminParseResult({required this.points, required this.warning});
}
