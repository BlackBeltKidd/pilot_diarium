import '../core/currency_and_audit.dart';
import '../core/flight_time.dart';
import '../database/database_helper.dart';
import '../models/flight_record.dart';

typedef JsonRow = Map<String, dynamic>;
typedef ImportCounts = Map<String, int>;

enum ImportSourceFormat {
  myFlightbook,
  foreFlight,
  logTenPro,
  genericCsv,
}

extension ImportSourceFormatLabel on ImportSourceFormat {
  String get label {
    switch (this) {
      case ImportSourceFormat.myFlightbook:
        return 'MyFlightbook';
      case ImportSourceFormat.foreFlight:
        return 'ForeFlight';
      case ImportSourceFormat.logTenPro:
        return 'LogTen Pro';
      case ImportSourceFormat.genericCsv:
        return 'Generic CSV/TSV';
    }
  }
}

class ParsedAircraftEntry {
  final String tailNumber;
  final String modelCode;
  final String aircraftClass;
  final String engineType;
  final bool isComplex;
  final bool isRetractable;
  final bool isHighPerf;
  final bool isTAA;

  const ParsedAircraftEntry({
    required this.tailNumber,
    required this.modelCode,
    required this.aircraftClass,
    required this.engineType,
    this.isComplex = false,
    this.isRetractable = false,
    this.isHighPerf = false,
    this.isTAA = false,
  });
}

class ParsedFlightEntry {
  final FlightRecord flight;
  final int totalTimeMin;
  final int picMin;
  final int sicMin;
  final int nightMin;
  final int xcMin;
  final int instMin;
  final String? externalSourceId;
  final JsonRow extraFields;
  final bool isDuplicate;
  final List<AuditFinding> auditFindings;

  const ParsedFlightEntry({
    required this.flight,
    required this.totalTimeMin,
    required this.picMin,
    required this.sicMin,
    required this.nightMin,
    required this.xcMin,
    required this.instMin,
    this.externalSourceId,
    required this.extraFields,
    required this.isDuplicate,
    required this.auditFindings,
  });
}

class ImportPreview {
  final ImportSourceFormat sourceFormat;
  final String? fileName;
  final List<ParsedAircraftEntry> aircraft;
  final List<ParsedFlightEntry> flights;
  final int duplicateCount;
  final int warningFlightCount;
  final int totalTimeMin;
  final int picMin;
  final int nightMin;
  final int xcMin;
  final int instMin;

  const ImportPreview({
    required this.sourceFormat,
    required this.fileName,
    required this.aircraft,
    required this.flights,
    required this.duplicateCount,
    required this.warningFlightCount,
    required this.totalTimeMin,
    required this.picMin,
    required this.nightMin,
    required this.xcMin,
    required this.instMin,
  });

  int get newFlightCount => flights.length - duplicateCount;
}

class ImportCommitResult {
  final String batchId;
  final ImportSourceFormat sourceFormat;
  final int aircraftSaved;
  final int flightsSaved;
  final int duplicatesSkipped;

  const ImportCommitResult({
    required this.batchId,
    required this.sourceFormat,
    required this.aircraftSaved,
    required this.flightsSaved,
    required this.duplicatesSkipped,
  });
}

class ImportHelper {
  static const Set<String> _knownKeys = {
    'date',
    'flightdate',
    'flightflightdate',
    'aircraftid',
    'aircraftaircraftid',
    'tail',
    'tailnumber',
    'registration',
    'equipmenttype',
    'makemodel',
    'model',
    'modelname',
    'aircrafttype',
    'aircrafttypetype',
    'type',
    'typecode',
    'aircraftmodel',
    'from',
    'departure',
    'origin',
    'flightfrom',
    'to',
    'arrival',
    'destination',
    'flightto',
    'route',
    'flightroute',
    'distance',
    'dist',
    'totaltime',
    'totalflighttime',
    'flighttotaltime',
    'time',
    'total',
    'duration',
    'night',
    'flightnight',
    'actualinstrument',
    'actualinst',
    'actual',
    'imc',
    'ifr',
    'flightactualinstrument',
    'simulatedinstrument',
    'siminst',
    'simulated',
    'hood',
    'flightsimulatedinstrument',
    'simulatedflight',
    'simulator',
    'sim',
    'groundtrainer',
    'groundsimulator',
    'flightsimulator',
    'pic',
    'flightpic',
    'sic',
    'flightsic',
    'dualreceived',
    'dualrcvd',
    'dual',
    'flightdualreceived',
    'dualgiven',
    'instructor',
    'asinstructor',
    'cfi',
    'flightdualgiven',
    'solo',
    'flightsolo',
    'crosscountry',
    'xc',
    'xcountry',
    'crosscountrytime',
    'flightcrosscountry',
    'dualreceivednight',
    'dualnight',
    'picnight',
    'xcnight',
    'flightrule',
    'rules',
    'totalduty',
    'duty',
    'daytakeoffs',
    'dayto',
    'takeoffs',
    'flightdaytakeoffs',
    'daylandingsfullstop',
    'fsdaylandings',
    'daylandings',
    'dayldg',
    'landings',
    'alllandings',
    'flightdaylandings',
    'nighttakeoffs',
    'nightto',
    'flightnighttakeoffs',
    'nightlandingsfullstop',
    'fsnightlandings',
    'nightlandings',
    'nightldg',
    'flightnightlandings',
    'approach1',
    'approach2',
    'approach3',
    'approach4',
    'approach5',
    'approach6',
    'approaches',
    'approachnames',
    'flighttotalapproaches',
    'flightselectedapproach1',
    'flightselectedapproach2',
    'flightselectedapproach3',
    'holds',
    'hold',
    'holding',
    'flightholds',
    'pilotcomments',
    'remarks',
    'comments',
    'flightremarks',
    'hobbsstart',
    'hobbsend',
    'tachstart',
    'tachend',
    'timeout',
    'timein',
    'blockout',
    'blockin',
    'enginestart',
    'engineend',
    'flightactualdeparturetime',
    'flightactualarrivaltime',
    'instructorname',
    'flightid',
    'flightkey',
  };

  /// Backward-compatible one-shot import wrapper.
  static Future<ImportCounts> processSmartImport(
    String rawText, {
    String? fileName,
    bool skipDuplicates = true,
  }) async {
    final preview = await analyzeImport(rawText, fileName: fileName);
    final result = await commitImport(preview, skipDuplicates: skipDuplicates);
    return {
      'aircraft': result.aircraftSaved,
      'flights': result.flightsSaved,
      'duplicates': result.duplicatesSkipped,
    };
  }

  /// Parses without touching SQLite so the UI can show a full reconciliation
  /// diff, duplicate count, and audit warnings before committing.
  static Future<ImportPreview> analyzeImport(
    String rawText, {
    String? fileName,
    bool checkDatabaseDuplicates = true,
  }) async {
    final sanitized = rawText.replaceAll('\uFEFF', '').replaceAll('\x00', '');
    final format = detectFormat(sanitized);

    final sections = _splitIntoSections(sanitized);
    final parsedAircraft = sections.aircraftText.isNotEmpty
        ? parseAircraftTable(sections.aircraftText)
        : <ParsedAircraftEntry>[];

    // Build merged hangar lookup: existing SQLite hangar + newly parsed aircraft table
    final Map<String, JsonRow> hangarMap = {};
    if (checkDatabaseDuplicates) {
      final existingHangar = await DatabaseHelper.instance.getFullHangar();
      for (final ac in existingHangar) {
        final key = ac['id']?.toString().trim().toUpperCase() ?? '';
        if (key.isNotEmpty) hangarMap[key] = ac;
      }
    }
    for (final ac in parsedAircraft) {
      hangarMap[ac.tailNumber.toUpperCase()] = {
        'id': ac.tailNumber,
        'type': ac.modelCode,
        'class': ac.aircraftClass,
        'engineType': ac.engineType,
        'isComplex': ac.isComplex ? 1 : 0,
        'isRetractable': ac.isRetractable ? 1 : 0,
        'isHighPerf': ac.isHighPerf ? 1 : 0,
        'isTAA': ac.isTAA ? 1 : 0,
      };
    }

    final rawFlights = sections.flightsText.isNotEmpty
        ? _parseFlightsWithMetadata(sections.flightsText, hangarMap, format)
        : <_RawParsedFlight>[];

    final List<ParsedFlightEntry> entries = [];
    int dupes = 0;
    int warnCount = 0;
    int sumTotalMin = 0;
    int sumPicMin = 0;
    int sumNightMin = 0;
    int sumXcMin = 0;
    int sumInstMin = 0;

    for (final item in rawFlights) {
      final f = item.flight;
      final isoPrefix = f.date.toIso8601String().substring(0, 10);
      bool isDupe = false;
      if (checkDatabaseDuplicates) {
        isDupe = await DatabaseHelper.instance.hasDuplicateFlight(
          isoDatePrefix: isoPrefix,
          aircraftId: f.aircraftId,
          departure: f.departure,
          arrival: f.arrival,
          totalTimeMin: item.totalTimeMin,
        );
      }

      final auditRow = <String, dynamic>{
        'totalTimeMin': item.totalTimeMin,
        'picMin': item.picMin,
        'sicMin': item.sicMin,
        'nightMin': item.nightMin,
        'xcAllMin': item.xcMin,
        'actualInstMin': FlightTime.parseToMinutes(f.actualInstrument),
        'simInstMin': FlightTime.parseToMinutes(f.simulatedInstrument),
        'simulatorMin': FlightTime.parseToMinutes(f.simulator),
        'dualReceivedMin': FlightTime.parseToMinutes(f.dualReceived),
        'dualGivenMin': FlightTime.parseToMinutes(f.dualGiven),
        'nightLandings': f.nightLandings,
        'instructorSignaturePath': f.instructorSignaturePath,
      };
      final findings = RegulatoryEngine.auditFlight(auditRow);

      if (isDupe) dupes++;
      if (findings.isNotEmpty) warnCount++;

      sumTotalMin += item.totalTimeMin;
      sumPicMin += item.picMin;
      sumNightMin += item.nightMin;
      sumXcMin += item.xcMin;
      sumInstMin += item.instMin;

      entries.add(
        ParsedFlightEntry(
          flight: f,
          totalTimeMin: item.totalTimeMin,
          picMin: item.picMin,
          sicMin: item.sicMin,
          nightMin: item.nightMin,
          xcMin: item.xcMin,
          instMin: item.instMin,
          externalSourceId: item.externalSourceId,
          extraFields: item.extraFields,
          isDuplicate: isDupe,
          auditFindings: findings,
        ),
      );
    }

    return ImportPreview(
      sourceFormat: format,
      fileName: fileName,
      aircraft: parsedAircraft,
      flights: entries,
      duplicateCount: dupes,
      warningFlightCount: warnCount,
      totalTimeMin: sumTotalMin,
      picMin: sumPicMin,
      nightMin: sumNightMin,
      xcMin: sumXcMin,
      instMin: sumInstMin,
    );
  }

  /// Commits a previewed import atomically under a unique importBatchId
  /// so the entire import can be rolled back in one tap.
  static Future<ImportCommitResult> commitImport(
    ImportPreview preview, {
    bool skipDuplicates = true,
  }) async {
    final batchId = 'batch_${DateTime.now().toUtc().millisecondsSinceEpoch}';
    int aircraftSaved = 0;

    for (final ac in preview.aircraft) {
      await DatabaseHelper.instance.insertOrUpdateModel({
        'modelCode': ac.modelCode,
        'aircraftClass': ac.aircraftClass,
        'engineType': ac.engineType,
        'isComplex': ac.isComplex ? 1 : 0,
        'isRetractable': ac.isRetractable ? 1 : 0,
        'isHighPerf': ac.isHighPerf ? 1 : 0,
      });
      await DatabaseHelper.instance.insertOrUpdateTail({
        'tailNumber': ac.tailNumber,
        'modelCode': ac.modelCode,
        'isTAA': ac.isTAA ? 1 : 0,
        'isFavorite': 0,
      });
      aircraftSaved++;
    }

    int flightsSaved = 0;
    int duplicatesSkipped = 0;
    int importedTotalMin = 0;

    for (final entry in preview.flights) {
      if (skipDuplicates && entry.isDuplicate) {
        duplicatesSkipped++;
        continue;
      }
      final id = await DatabaseHelper.instance.insertFlight(
        entry.flight,
        importBatchId: batchId,
        externalSourceId: entry.externalSourceId,
        extraFields: entry.extraFields,
        syncToCloud: false,
      );
      if (id != -1) {
        flightsSaved++;
        importedTotalMin += entry.totalTimeMin;
      }
    }

    if (flightsSaved > 0) {
      await DatabaseHelper.instance.recordImportBatch(
        batchId: batchId,
        sourceSystem: preview.sourceFormat.label,
        sourceFilename: preview.fileName,
        rowCount: flightsSaved,
        sourceTotalMin: preview.totalTimeMin,
        importedTotalMin: importedTotalMin,
      );
    }

    if (aircraftSaved > 0 || flightsSaved > 0) {
      await DatabaseHelper.instance.pushLocalFlightsToCloud();
    }

    return ImportCommitResult(
      batchId: batchId,
      sourceFormat: preview.sourceFormat,
      aircraftSaved: aircraftSaved,
      flightsSaved: flightsSaved,
      duplicatesSkipped: duplicatesSkipped,
    );
  }

  // =======================================================
  // FORMAT DETECTION & SECTION SPLITTING
  // =======================================================

  static ImportSourceFormat detectFormat(String rawText) {
    final lower = rawText.toLowerCase();
    if (lower.contains('flight_flightdate') ||
        lower.contains('aircraft_aircraftid') ||
        lower.contains('flight_totaltime')) {
      return ImportSourceFormat.logTenPro;
    }
    if (lower.contains('flights table') ||
        lower.contains('aircraft table') ||
        lower.contains('foreflight logbook import') ||
        (lower.contains('daylandingsfullstop') &&
            lower.contains('approach1'))) {
      return ImportSourceFormat.foreFlight;
    }
    if (lower.contains('total flight time') ||
        lower.contains('fs day landings') ||
        lower.contains('ground simulator') ||
        (lower.contains('tail number') && lower.contains('x-country'))) {
      return ImportSourceFormat.myFlightbook;
    }
    return ImportSourceFormat.genericCsv;
  }

  static _SplitSections _splitIntoSections(String rawText) {
    final lines = rawText.split(RegExp(r'\r\n|\r|\n'));
    final lowerAll = rawText.toLowerCase();

    final hasSectionHeaders = lowerAll.contains('table: flights') ||
        lowerAll.contains('flights table') ||
        lowerAll.contains('table: aircraft') ||
        lowerAll.contains('aircraft table');

    if (!hasSectionHeaders) {
      final firstLower = lines.isNotEmpty ? lines.first.toLowerCase() : '';
      if (firstLower.contains('aircraft') && !firstLower.contains('date')) {
        return _SplitSections(aircraftText: rawText, flightsText: '');
      }
      return _SplitSections(aircraftText: '', flightsText: rawText);
    }

    final aircraftLines = <String>[];
    final flightLines = <String>[];
    bool inAircraft = false;
    bool inFlights = false;

    for (final line in lines) {
      final clean = line
          .toLowerCase()
          .replaceAll(',', '')
          .replaceAll('\t', '')
          .replaceAll('"', '')
          .trim();

      if (clean.startsWith('table: aircraft') ||
          clean.startsWith('aircraft table') ||
          clean.startsWith('vehicles table')) {
        inAircraft = true;
        inFlights = false;
        continue;
      }
      if (clean.startsWith('table: flights') ||
          clean.startsWith('flights table')) {
        inAircraft = false;
        inFlights = true;
        continue;
      }
      if (clean.startsWith('table: certificates') ||
          clean.startsWith('certificates table') ||
          clean.startsWith('table: endorsements') ||
          clean.startsWith('endorsements table')) {
        inAircraft = false;
        inFlights = false;
        continue;
      }

      if (line.trim().isNotEmpty) {
        if (inAircraft) {
          aircraftLines.add(line);
        } else if (inFlights) {
          flightLines.add(line);
        }
      }
    }

    return _SplitSections(
      aircraftText: aircraftLines.join('\n'),
      flightsText: flightLines.join('\n'),
    );
  }

  // =======================================================
  // AIRCRAFT TABLE PARSER (PURE, TESTABLE)
  // =======================================================

  static List<ParsedAircraftEntry> parseAircraftTable(String rawText) {
    final delimiter = _detectDelimiter(rawText);
    final rows = parseDelimitedTable(rawText, delimiter);
    if (rows.length < 2) return [];

    // Locate header row (ForeFlight often puts a "Text,Text,Number" type row right below it)
    int headerRowIdx = 0;
    for (int i = 0; i < rows.length; i++) {
      final normalized = rows[i].map(_normalizeHeader).toList();
      if (normalized.contains('aircraftid') ||
          normalized.contains('tail') ||
          normalized.contains('tailnumber') ||
          normalized.contains('registration')) {
        headerRowIdx = i;
        break;
      }
    }

    final headers = rows[headerRowIdx].map(_normalizeHeader).toList();
    int col(List<String> names) {
      for (final n in names) {
        final idx = headers.indexOf(n);
        if (idx != -1) return idx;
      }
      return -1;
    }

    final tailIdx = col(['aircraftid', 'tail', 'tailnumber', 'registration']);
    final typeIdx =
        col(['typecode', 'type', 'model', 'makemodel', 'equipmenttype']);
    final classIdx = col([
      'categoryclass',
      'aircraftclassfaa',
      'aircraftclass',
      'class',
      'category',
    ]);
    final engineIdx = col(['enginetype', 'powerplant']);
    final gearIdx = col(['geartype']);
    final complexIdx = col(['complex', 'iscomplex']);
    final hpIdx = col(['highperformance', 'ishighperf', 'hp']);
    final taaIdx = col(['technicallyadvanced', 'taa', 'istaa']);

    if (tailIdx == -1) return [];

    final List<ParsedAircraftEntry> result = [];
    for (int i = headerRowIdx + 1; i < rows.length; i++) {
      final cols = rows[i];
      if (cols.length <= tailIdx) continue;

      final tail = cols[tailIdx].trim().toUpperCase();
      if (tail.isEmpty || tail == 'TEXT' || tail == 'AIRCRAFTID') continue;

      final type = (typeIdx != -1 && cols.length > typeIdx)
          ? cols[typeIdx].trim().toUpperCase()
          : '';
      final rawClass = (classIdx != -1 && cols.length > classIdx)
          ? cols[classIdx].trim().toLowerCase()
          : '';
      final rawEngine = (engineIdx != -1 && cols.length > engineIdx)
          ? cols[engineIdx].trim().toLowerCase()
          : '';
      final rawGear = (gearIdx != -1 && cols.length > gearIdx)
          ? cols[gearIdx].trim().toLowerCase()
          : '';

      final aircraftClass = _normalizeAircraftClass(rawClass);
      final engineType = _normalizeEngineType(rawEngine);
      final isComplex = complexIdx != -1 &&
          cols.length > complexIdx &&
          _parseBool(cols[complexIdx]);
      final isHp =
          hpIdx != -1 && cols.length > hpIdx && _parseBool(cols[hpIdx]);
      final isTaa =
          taaIdx != -1 && cols.length > taaIdx && _parseBool(cols[taaIdx]);
      final isRetractable = rawGear.contains('retract') || isComplex;

      result.add(
        ParsedAircraftEntry(
          tailNumber: tail,
          modelCode: type.isEmpty ? 'UNKNOWN' : type,
          aircraftClass: aircraftClass,
          engineType: engineType,
          isComplex: isComplex,
          isRetractable: isRetractable,
          isHighPerf: isHp,
          isTAA: isTaa,
        ),
      );
    }
    return result;
  }

  // =======================================================
  // UNIVERSAL FLIGHT PARSER (RFC 4180 MULTI-LINE SAFE)
  // =======================================================

  static List<FlightRecord> parseUniversalFile(
    String rawText,
    Map<String, JsonRow> hangarMap,
  ) {
    final format = detectFormat(rawText);
    return _parseFlightsWithMetadata(rawText, hangarMap, format)
        .map((e) => e.flight)
        .toList();
  }

  static List<_RawParsedFlight> _parseFlightsWithMetadata(
    String rawText,
    Map<String, JsonRow> hangarMap,
    ImportSourceFormat format,
  ) {
    final delimiter = _detectDelimiter(rawText);
    final rows = parseDelimitedTable(rawText, delimiter);
    if (rows.isEmpty) return [];

    int headerIndex = -1;
    for (int i = 0; i < rows.length; i++) {
      final joined =
          rows[i].map(_normalizeHeader).where((h) => h.isNotEmpty).toSet();
      final hasDate = joined.contains('date') ||
          joined.contains('flightdate') ||
          joined.contains('flightflightdate');
      final hasTailOrRoute = joined.contains('aircraftid') ||
          joined.contains('aircraftaircraftid') ||
          joined.contains('tailnumber') ||
          joined.contains('tail') ||
          joined.contains('route') ||
          joined.contains('from') ||
          joined.contains('flightfrom');

      if (hasDate && hasTailOrRoute) {
        headerIndex = i;
        break;
      }
    }

    if (headerIndex == -1) return [];

    final rawHeaders = rows[headerIndex];
    final normalizedHeaders = rawHeaders.map(_normalizeHeader).toList();
    final List<_RawParsedFlight> output = [];

    for (int i = headerIndex + 1; i < rows.length; i++) {
      final values = rows[i];
      if (values.every((v) => v.trim().isEmpty)) continue;

      final JsonRow rowData = {};
      final JsonRow extraFields = {};

      for (int j = 0; j < normalizedHeaders.length && j < values.length; j++) {
        final normKey = normalizedHeaders[j];
        final rawHeader = rawHeaders[j].trim();
        final val = values[j].trim();
        if (normKey.isEmpty) continue;

        rowData[normKey] = val;
        if (val.isNotEmpty && !_knownKeys.contains(normKey)) {
          extraFields[rawHeader] = val;
        }
      }

      // Skip ForeFlight's data-type metadata row ("Date,Text,Text,...")
      final firstDateRaw = _firstNonEmpty(
        rowData,
        ['date', 'flightdate', 'flightflightdate'],
      ).toLowerCase();
      if (firstDateRaw.isEmpty ||
          firstDateRaw == 'date' ||
          firstDateRaw == 'yyyy-mm-dd') {
        continue;
      }

      final parsed =
          _buildFlightFromMap(rowData, extraFields, hangarMap, format);
      if (parsed != null) output.add(parsed);
    }

    return output;
  }

  static _RawParsedFlight? _buildFlightFromMap(
    JsonRow rowData,
    JsonRow extraFields,
    Map<String, JsonRow> hangarMap,
    ImportSourceFormat format,
  ) {
    final rawDate = _firstNonEmpty(
      rowData,
      ['date', 'flightdate', 'flightflightdate'],
    );
    if (rawDate.isEmpty) return null;

    final tail = _firstNonEmpty(
      rowData,
      [
        'aircraftid',
        'aircraftaircraftid',
        'tailnumber',
        'tail',
        'registration'
      ],
    ).toUpperCase();

    String type = _firstNonEmpty(
      rowData,
      [
        'aircrafttypetype',
        'typecode',
        'aircrafttype',
        'model',
        'modelname',
        'makemodel',
        'equipmenttype',
        'type',
        'aircraftmodel',
      ],
    ).toUpperCase();

    String engine = 'Piston';
    String aClass = 'ASEL (Airplane Single-Engine Land)';
    bool isComplex = false;
    bool isRetractable = false;
    bool isHighPerf = false;
    bool isTAA = false;

    if (tail.isNotEmpty && hangarMap.containsKey(tail)) {
      final ac = hangarMap[tail]!;
      if (type.isEmpty) {
        type = (ac['type'] ?? ac['typeCode'] ?? ac['modelCode'] ?? '')
            .toString()
            .toUpperCase();
      }
      engine = (ac['engineType']?.toString().isNotEmpty ?? false)
          ? ac['engineType'].toString()
          : engine;
      aClass =
          ((ac['class'] ?? ac['aircraftClass'])?.toString().isNotEmpty ?? false)
              ? (ac['class'] ?? ac['aircraftClass']).toString()
              : aClass;
      isComplex = _parseBool(ac['isComplex']);
      isRetractable = _parseBool(ac['isRetractable']);
      isHighPerf = _parseBool(ac['isHighPerf'] ?? ac['isHighPerformance']);
      isTAA = _parseBool(ac['isTAA']);
    }

    // Route extraction (handles MyFlightbook's single "Route" column seamlessly)
    String dep = _firstNonEmpty(
      rowData,
      ['from', 'flightfrom', 'departure', 'origin'],
    ).toUpperCase();
    String arr = _firstNonEmpty(
      rowData,
      ['to', 'flightto', 'arrival', 'destination'],
    ).toUpperCase();
    String route =
        _firstNonEmpty(rowData, ['route', 'flightroute']).toUpperCase();

    if (dep.isEmpty && arr.isEmpty && route.isNotEmpty) {
      final tokens = route
          .split(RegExp(r'[\s,\-/]+'))
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      if (tokens.length == 1) {
        dep = tokens.first;
        arr = tokens.first;
        route = '';
      } else if (tokens.length == 2) {
        dep = tokens.first;
        arr = tokens.last;
        route = '';
      } else if (tokens.length > 2) {
        dep = tokens.first;
        arr = tokens.last;
        route = tokens.sublist(1, tokens.length - 1).join(' ');
      }
    }

    // Exact integer-minute parsing (handles decimals AND LogTen H:MM)
    final totalMin = _parseMinutesAny(rowData, [
      'totalflighttime',
      'totaltime',
      'flighttotaltime',
      'time',
      'total',
      'duration',
    ]);
    final picMin = _parseMinutesAny(rowData, ['pic', 'flightpic']);
    final sicMin = _parseMinutesAny(rowData, ['sic', 'flightsic']);
    final nightMin = _parseMinutesAny(rowData, ['night', 'flightnight']);
    final actualInstMin = _parseMinutesAny(rowData, [
      'actualinstrument',
      'imc',
      'actualinst',
      'actual',
      'flightactualinstrument',
      'ifr',
    ]);
    final simInstMin = _parseMinutesAny(rowData, [
      'simulatedinstrument',
      'siminst',
      'simulated',
      'hood',
      'flightsimulatedinstrument',
    ]);
    final simDevMin = _parseMinutesAny(rowData, [
      'groundsimulator',
      'simulatedflight',
      'simulator',
      'sim',
      'groundtrainer',
      'flightsimulator',
    ]);
    final dualRcvdMin = _parseMinutesAny(rowData, [
      'dualreceived',
      'dualrcvd',
      'dual',
      'flightdualreceived',
    ]);
    final dualGivenMin = _parseMinutesAny(rowData, [
      'dualgiven',
      'cfi',
      'instructor',
      'asinstructor',
      'flightdualgiven',
    ]);
    final soloMin = _parseMinutesAny(rowData, ['solo', 'flightsolo']);
    final xcMin = _parseMinutesAny(rowData, [
      'xcountry',
      'crosscountry',
      'xc',
      'crosscountrytime',
      'flightcrosscountry',
    ]);
    final dutyMin = _parseMinutesAny(rowData, ['totalduty', 'duty']);

    // Landings (prefer Full Stop columns for currency accuracy)
    final dayLdgFs = _parseIntAny(rowData, [
      'fsdaylandings',
      'daylandingsfullstop',
      'daylandings',
      'flightdaylandings',
      'dayldg',
    ]);
    final nightLdgFs = _parseIntAny(rowData, [
      'fsnightlandings',
      'nightlandingsfullstop',
      'nightlandings',
      'flightnightlandings',
      'nightldg',
    ]);
    final allLandings = _parseIntAny(rowData, ['landings', 'alllandings']);
    final effectiveDayLdg =
        (dayLdgFs == 0 && nightLdgFs == 0 && allLandings > 0)
            ? allLandings
            : dayLdgFs;

    // Approaches (unpacks ForeFlight semicolon format, MyFlightbook Approach Name(s), and LogTen)
    final parsedApproaches = _extractApproaches(rowData);
    if (parsedApproaches.length > 3) {
      extraFields['overflowApproaches'] = parsedApproaches.sublist(3);
    }

    final externalId = _firstNonEmpty(rowData, ['flightid', 'flightkey']);
    final remarks = _firstNonEmpty(
      rowData,
      ['pilotcomments', 'comments', 'remarks', 'flightremarks'],
    );

    final record = FlightRecord(
      date: _parseDate(rawDate),
      aircraftId: tail,
      aircraftType: type,
      aircraftClass: aClass,
      engineType: engine,
      isComplex: isComplex,
      isRetractable: isRetractable,
      isHighPerformance: isHighPerf,
      isTAA: isTAA,
      departure: dep,
      route: route,
      arrival: arr,
      distance: _parseDouble(_firstNonEmpty(rowData, ['distance', 'dist'])),
      totalTime: FlightTime.minutesToDecimalDouble(totalMin),
      night: FlightTime.minutesToDecimalDouble(nightMin),
      actualInstrument: FlightTime.minutesToDecimalDouble(actualInstMin),
      simulatedInstrument: FlightTime.minutesToDecimalDouble(simInstMin),
      simulator: FlightTime.minutesToDecimalDouble(simDevMin),
      pic: FlightTime.minutesToDecimalDouble(picMin),
      sic: FlightTime.minutesToDecimalDouble(sicMin),
      dualReceived: FlightTime.minutesToDecimalDouble(dualRcvdMin),
      dualGiven: FlightTime.minutesToDecimalDouble(dualGivenMin),
      solo: FlightTime.minutesToDecimalDouble(soloMin),
      crossCountry: FlightTime.minutesToDecimalDouble(xcMin),
      dualReceivedNight: _parseDouble(
        _firstNonEmpty(rowData, ['dualreceivednight', 'dualnight']),
      ),
      picNight: _parseDouble(_firstNonEmpty(rowData, ['picnight'])),
      xcNight: _parseDouble(_firstNonEmpty(rowData, ['xcnight'])),
      flightRule: _firstNonEmpty(rowData, ['flightrule', 'rules']).isEmpty
          ? 'Part 91'
          : _firstNonEmpty(rowData, ['flightrule', 'rules']),
      totalDuty: FlightTime.minutesToDecimalDouble(dutyMin),
      dayTakeoffs: _parseIntAny(
        rowData,
        ['daytakeoffs', 'flightdaytakeoffs', 'dayto', 'takeoffs'],
      ),
      dayLandings: effectiveDayLdg,
      nightTakeoffs: _parseIntAny(
        rowData,
        ['nighttakeoffs', 'flightnighttakeoffs', 'nightto'],
      ),
      nightLandings: nightLdgFs,
      approach1: parsedApproaches.isNotEmpty ? parsedApproaches[0] : '',
      approach2: parsedApproaches.length > 1 ? parsedApproaches[1] : '',
      approach3: parsedApproaches.length > 2 ? parsedApproaches[2] : '',
      holds: _parseIntAny(rowData, ['holds', 'hold', 'holding', 'flightholds']),
      remarks: remarks,
      hobbsStart: _parseNullableDouble(rowData['hobbsstart']),
      hobbsEnd: _parseNullableDouble(rowData['hobbsend']),
      tachStart: _parseNullableDouble(rowData['tachstart']),
      tachEnd: _parseNullableDouble(rowData['tachend']),
      blockOut: _nullableStr(_firstNonEmpty(rowData, [
        'blockout',
        'timeout',
        'enginestart',
        'flightactualdeparturetime',
      ])),
      blockIn: _nullableStr(_firstNonEmpty(rowData, [
        'blockin',
        'timein',
        'engineend',
        'flightactualarrivaltime',
      ])),
      instructorName: _nullableStr(rowData['instructorname']),
      isSimulatedFlight: simDevMin > 0 && totalMin == 0,
    );

    return _RawParsedFlight(
      flight: record,
      totalTimeMin: totalMin,
      picMin: picMin,
      sicMin: sicMin,
      nightMin: nightMin,
      xcMin: xcMin,
      instMin: actualInstMin + simInstMin,
      externalSourceId: externalId.isEmpty ? null : externalId,
      extraFields: extraFields,
    );
  }

  // =======================================================
  // RFC 4180 DELIMITED PARSER & HELPERS
  // =======================================================

  static List<List<String>> parseDelimitedTable(
    String rawText,
    String delimiter,
  ) {
    final List<List<String>> rows = [];
    List<String> currentRow = [];
    final StringBuffer currentField = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < rawText.length; i++) {
      final char = rawText[i];

      if (inQuotes) {
        if (char == '"') {
          if (i + 1 < rawText.length && rawText[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(char);
        }
      } else {
        if (char == '"') {
          inQuotes = true;
        } else if (char == delimiter) {
          currentRow.add(currentField.toString());
          currentField.clear();
        } else if (char == '\r') {
          if (i + 1 < rawText.length && rawText[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = [];
        } else if (char == '\n') {
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = [];
        } else {
          currentField.write(char);
        }
      }
    }

    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      rows.add(currentRow);
    }

    return rows;
  }

  static String _detectDelimiter(String rawText) {
    final sampleLines = rawText.split(RegExp(r'\r\n|\r|\n')).take(10);
    int tabs = 0;
    int commas = 0;
    for (final line in sampleLines) {
      tabs += '\t'.allMatches(line).length;
      commas += ','.allMatches(line).length;
    }
    return tabs > commas ? '\t' : ',';
  }

  static String _normalizeHeader(String raw) =>
      raw.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _firstNonEmpty(JsonRow row, List<String> keys) {
    for (final k in keys) {
      final val = row[k]?.toString().trim() ?? '';
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  static int _parseMinutesAny(JsonRow row, List<String> keys) {
    final raw = _firstNonEmpty(row, keys);
    return raw.isEmpty ? 0 : FlightTime.parseToMinutes(raw);
  }

  static int _parseIntAny(JsonRow row, List<String> keys) {
    final raw = _firstNonEmpty(row, keys);
    if (raw.isEmpty) return 0;
    return int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  }

  static double _parseDouble(dynamic val) =>
      double.tryParse(
        val?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? '',
      ) ??
      0.0;

  static double? _parseNullableDouble(dynamic val) {
    final s = val?.toString().trim() ?? '';
    if (s.isEmpty) return null;
    return double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));
  }

  static String? _nullableStr(dynamic val) {
    final s = val?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  static bool _parseBool(dynamic val) {
    if (val == true) return true;
    final s = val?.toString().trim().toLowerCase() ?? '';
    return s == 'true' || s == '1' || s == 'yes' || s == 'x';
  }

  static List<String> _extractApproaches(JsonRow rowData) {
    final List<String> list = [];

    // 1. ForeFlight Approach1..6 ("1;ILS;08;TJSJ;notes") or LogTen selectedApproach1..3
    for (final key in [
      'approach1',
      'approach2',
      'approach3',
      'approach4',
      'approach5',
      'approach6',
      'flightselectedapproach1',
      'flightselectedapproach2',
      'flightselectedapproach3',
    ]) {
      final raw = rowData[key]?.toString().trim() ?? '';
      if (raw.isEmpty) continue;
      if (raw.contains(';')) {
        final parts = raw.split(';').map((p) => p.trim()).toList();
        final count = int.tryParse(parts.isNotEmpty ? parts[0] : '1') ?? 1;
        final type = parts.length > 1 ? parts[1] : '';
        final rwy = parts.length > 2 ? parts[2] : '';
        final apt = parts.length > 3 ? parts[3] : '';
        final formatted = [type, rwy, apt].where((p) => p.isNotEmpty).join(' ');
        final label = formatted.isEmpty ? raw : formatted;
        for (int c = 0; c < (count > 0 ? count : 1); c++) {
          list.add(label);
        }
      } else {
        list.add(raw);
      }
    }

    // 2. MyFlightbook "Approach Name(s)" + numeric "Approaches" count
    final mfbNames = rowData['approachnames']?.toString().trim() ?? '';
    if (list.isEmpty && mfbNames.isNotEmpty) {
      for (final item in mfbNames.split(RegExp(r'[,;]+'))) {
        final clean = item.trim();
        if (clean.isNotEmpty) list.add(clean);
      }
    }

    final numericApproaches =
        _parseIntAny(rowData, ['approaches', 'flighttotalapproaches']);
    while (list.length < numericApproaches && list.length < 6) {
      list.add('IAP');
    }

    return list;
  }

  static DateTime _parseDate(String rawDate) {
    final direct = DateTime.tryParse(rawDate.trim());
    if (direct != null) return direct;

    try {
      final dateOnly = rawDate.trim().split(' ').first;
      final parts = dateOnly.split(RegExp(r'[-/]'));
      if (parts.length == 3) {
        if (parts[0].length == 4) {
          return DateTime(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          );
        }
        int year = int.parse(parts[2]);
        if (year < 100) year += 2000;
        final month = int.parse(parts[0]);
        final day = int.parse(parts[1]);
        return DateTime(year, month, day);
      }
    } catch (_) {
      // Fallback to today if malformed
    }
    return DateTime.now();
  }

  static String _normalizeAircraftClass(String rawClass) {
    if (rawClass.contains('multi') && rawClass.contains('land')) {
      return 'AMEL (Airplane Multi-Engine Land)';
    }
    if (rawClass.contains('single') && rawClass.contains('sea')) {
      return 'ASES (Airplane Single-Engine Sea)';
    }
    if (rawClass.contains('multi') && rawClass.contains('sea')) {
      return 'AMES (Airplane Multi-Engine Sea)';
    }
    if (rawClass.contains('gyro')) {
      return 'Rotorcraft / Gyroplane';
    }
    if (rawClass.contains('rotor') || rawClass.contains('heli')) {
      return 'Rotorcraft / Helicopter';
    }
    if (rawClass.contains('glider')) {
      return 'Glider';
    }
    if (rawClass.contains('sim') ||
        rawClass.contains('ftd') ||
        rawClass.contains('atd') ||
        rawClass.contains('ffs')) {
      return 'Simulator';
    }
    return 'ASEL (Airplane Single-Engine Land)';
  }

  static String _normalizeEngineType(String rawEngine) {
    if (rawEngine.contains('turboprop')) return 'Turboprop';
    if (rawEngine.contains('jet') || rawEngine.contains('turbofan')) {
      return 'Turbojet / Turbofan';
    }
    if (rawEngine.contains('turboshaft')) return 'Turboshaft';
    if (rawEngine.contains('electric')) return 'Electric';
    if (rawEngine.contains('radial')) return 'Radial';
    if (rawEngine.contains('none') || rawEngine.contains('glider')) {
      return 'None (Glider)';
    }
    return 'Piston';
  }
}

class _SplitSections {
  final String aircraftText;
  final String flightsText;

  const _SplitSections({
    required this.aircraftText,
    required this.flightsText,
  });
}

class _RawParsedFlight {
  final FlightRecord flight;
  final int totalTimeMin;
  final int picMin;
  final int sicMin;
  final int nightMin;
  final int xcMin;
  final int instMin;
  final String? externalSourceId;
  final JsonRow extraFields;

  const _RawParsedFlight({
    required this.flight,
    required this.totalTimeMin,
    required this.picMin,
    required this.sicMin,
    required this.nightMin,
    required this.xcMin,
    required this.instMin,
    this.externalSourceId,
    required this.extraFields,
  });
}
