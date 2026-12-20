import '../models/flight_record.dart';
import '../database/database_helper.dart';

class ImportHelper {
  // --- THE NEW SUPER PARSER ---
  static Future<Map<String, int>> processSmartImport(String rawText) async {
    // 1. Destroy BOMs and Apple's invisible UTF-16 Null Bytes first
    rawText = rawText.replaceAll('\uFEFF', '').replaceAll('\x00', '');
    List<String> lines = rawText.split(RegExp(r'\r\n|\r|\n'));

    List<String> aircraftLines = [];
    List<String> flightLines = [];

    // Default assumption: It's a standard flight log
    bool isParsingAircraft = false;
    bool isParsingFlights = true;

    String fullTextLower = rawText.toLowerCase();

    if (fullTextLower.contains('table: flights') ||
        fullTextLower.contains('flights table') ||
        fullTextLower.contains('table: aircraft') ||
        fullTextLower.contains('aircraft table')) {
      isParsingFlights = false;
    } else if (lines.first.toLowerCase().contains('aircraft') &&
        !lines.first.toLowerCase().contains('date')) {
      isParsingAircraft = true;
      isParsingFlights = false;
    }

    // Scan Line by Line and Route Data
    for (String line in lines) {
      String lowerLine = line.toLowerCase().trim();

      // We strip the invisible commas ForeFlight adds so we can read the table names!
      String cleanLower =
          lowerLine.replaceAll(',', '').replaceAll('"', '').trim();

      // Look for ForeFlight or LogTen Section Dividers
      if (cleanLower.startsWith('table: aircraft') ||
          cleanLower.startsWith('aircraft table') ||
          cleanLower.startsWith('vehicles table')) {
        isParsingAircraft = true;
        isParsingFlights = false;
        continue;
      } else if (cleanLower.startsWith('table: flights') ||
          cleanLower.startsWith('flights table')) {
        isParsingAircraft = false;
        isParsingFlights = true;
        continue;
      } else if (cleanLower.startsWith('table: certificates') ||
          cleanLower.startsWith('certificates table') ||
          cleanLower.startsWith('table: endorsements')) {
        isParsingAircraft = false;
        isParsingFlights = false;
        continue;
      }

      // If the line has data, send it to the correct holding tank
      if (line.trim().isNotEmpty) {
        if (isParsingAircraft) {
          aircraftLines.add(line);
        } else if (isParsingFlights) {
          flightLines.add(line);
        }
      }
    }

    // Process the Aircraft Tank
    int aircraftAdded = 0;
    if (aircraftLines.isNotEmpty) {
      aircraftAdded = await parseAndSaveAircraft(aircraftLines.join('\n'));
    }

    // --- THE INJECTION FIX ---
    // ForeFlight flight logs don't include the Aircraft Type/Class (they only include the Tail).
    // So we fetch the entire hangar database we just populated, and inject the class/engine into the flight!
    final hangarData = await DatabaseHelper.instance.getAllAircraft();
    Map<String, Map<String, dynamic>> hangarMap = {};
    for (var ac in hangarData) {
      hangarMap[ac['tailNumber'].toString().toUpperCase()] = ac;
    }

    // Process the Flights Tank
    int flightsAdded = 0;
    if (flightLines.isNotEmpty) {
      List<FlightRecord> parsedFlights =
          parseUniversalFile(flightLines.join('\n'), hangarMap);
      for (var flight in parsedFlights) {
        int id = await DatabaseHelper.instance.insertFlight(flight);
        if (id != -1) flightsAdded++;
      }
    }

    return {'aircraft': aircraftAdded, 'flights': flightsAdded};
  }

  // --- THE AIRCRAFT PARSER ---
  static Future<int> parseAndSaveAircraft(String rawText) async {
    List<String> lines = rawText.split(RegExp(r'\r\n|\r|\n'));
    if (lines.isEmpty) return 0;

    List<String> headers =
        _splitLine(lines.first, lines.first.contains('\t') ? '\t' : ',');
    headers = headers
        .map((h) => h.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]'), ''))
        .toList();

    int tailIndex = -1, typeIndex = -1, classIndex = -1, engineIndex = -1;

    for (int i = 0; i < headers.length; i++) {
      String header = headers[i];
      if (header == 'aircraftid' ||
          header == 'tail' ||
          header == 'registration') {
        tailIndex = i;
      }
      if (header == 'typecode' ||
          header == 'type' ||
          header == 'equipmenttype' ||
          header == 'makemodel' ||
          header == 'model') {
        if (typeIndex == -1) {
          typeIndex = i; // Prefer the first match (TypeCode over Model)
        }
      }
      if (header == 'class' ||
          header == 'category' ||
          header == 'categoryclass' ||
          header == 'aircraftclassfaa' ||
          header == 'aircraftclass') {
        classIndex = i;
      }
      if (header == 'enginetype' || header == 'powerplant') engineIndex = i;
    }

    int successCount = 0;
    String delimiter = lines.first.contains('\t') ? '\t' : ',';

    for (int i = 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;

      List<String> columns = _splitLine(lines[i], delimiter);

      if (tailIndex != -1 && columns.length > tailIndex) {
        String tail = columns[tailIndex].replaceAll('"', '').trim();
        if (tail.isEmpty) continue;

        String type = typeIndex != -1 && columns.length > typeIndex
            ? columns[typeIndex].replaceAll('"', '').trim()
            : 'Unknown';

        String rawClass = classIndex != -1 && columns.length > classIndex
            ? columns[classIndex].replaceAll('"', '').trim().toLowerCase()
            : '';
        String aClass = 'ASEL (Airplane Single-Engine Land)';
        if (rawClass.contains('multi') && rawClass.contains('land')) {
          aClass = 'AMEL (Airplane Multi-Engine Land)';
        }
        if (rawClass.contains('single') && rawClass.contains('sea')) {
          aClass = 'ASES (Airplane Single-Engine Sea)';
        }
        if (rawClass.contains('multi') && rawClass.contains('sea')) {
          aClass = 'AMES (Airplane Multi-Engine Sea)';
        }
        if (rawClass.contains('rotor') || rawClass.contains('heli')) {
          aClass = 'Rotorcraft / Helicopter';
        }

        String rawEngine = engineIndex != -1 && columns.length > engineIndex
            ? columns[engineIndex].replaceAll('"', '').trim().toLowerCase()
            : '';
        String engine = 'Piston';
        if (rawEngine.contains('turboprop')) engine = 'Turboprop';
        if (rawEngine.contains('jet') || rawEngine.contains('turbofan')) {
          engine = 'Jet / Turbofan';
        }
        if (rawEngine.contains('electric')) engine = 'Electric';

        Map<String, dynamic> modelData = {
          'modelCode': type, // e.g., C172
          'aircraftClass': aClass, // e.g., ASEL
          'engineType': engine, // e.g., Piston
          'isComplex': 0, // Defaults for imported data
          'isRetractable': 0,
          'isHighPerf': 0,
        };
        await DatabaseHelper.instance.insertOrUpdateModel(modelData);

        Map<String, dynamic> tailData = {
          'tailNumber': tail, // e.g., N12345
          'modelCode': type, // This links it to the model above!
          'isTAA': 0,
          'isFavorite': 0,
        };
        await DatabaseHelper.instance.insertOrUpdateTail(tailData);

        successCount++;
      }
    }
    return successCount;
  }

  // --- THE UNIVERSAL FLIGHT PARSER ---
  static List<FlightRecord> parseUniversalFile(
      String rawText, Map<String, Map<String, dynamic>> hangarMap) {
    List<String> lines = rawText.split(RegExp(r'\r\n|\r|\n'));
    List<FlightRecord> importedFlights = [];

    if (lines.isEmpty) return importedFlights;

    int headerIndex = -1;
    String detectedDelimiter = ',';

    for (int i = 0; i < lines.length; i++) {
      String rawLine = lines[i];
      if (rawLine.trim().isEmpty) continue;
      String cleanLine =
          rawLine.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

      if (cleanLine.contains('date') &&
          (cleanLine.contains('aircraft') || cleanLine.contains('tail')) &&
          (cleanLine.contains('from') ||
              cleanLine.contains('route') ||
              cleanLine.contains('departure'))) {
        headerIndex = i;
        detectedDelimiter =
            rawLine.split('\t').length > rawLine.split(',').length ? '\t' : ',';
        break;
      }
    }

    if (headerIndex == -1) return importedFlights;

    List<String> headers = _splitLine(lines[headerIndex], detectedDelimiter)
        .map((h) => h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))
        .toList();

    for (int i = headerIndex + 1; i < lines.length; i++) {
      String line = lines[i].trim();
      if (line.isEmpty) continue;

      List<String> values = _splitLine(line, detectedDelimiter)
          .map((v) => v.trim().replaceAll('"', ''))
          .toList();
      Map<String, dynamic> rowData = {};

      for (int j = 0; j < headers.length && j < values.length; j++) {
        rowData[headers[j]] = values[j];
      }

      FlightRecord? flight = _buildFlightFromMap(rowData, hangarMap);
      if (flight != null) importedFlights.add(flight);
    }

    return importedFlights;
  }

  // --- UTILITY FUNCTIONS ---
  static List<String> _splitLine(String line, String delimiter) {
    List<String> row = [];
    StringBuffer current = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      String char = line[i];
      if (char == '"') {
        inQuotes = !inQuotes;
      } else if (char == delimiter && !inQuotes) {
        row.add(current.toString());
        current.clear();
      } else {
        current.write(char);
      }
    }
    row.add(current.toString());
    return row;
  }

  static double _parseDouble(dynamic val) =>
      double.tryParse(
          val?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? '') ??
      0.0;
  static int _parseInt(dynamic val) =>
      int.tryParse(val?.toString().replaceAll(RegExp(r'[^0-9]'), '') ?? '') ??
      0;
  static String _parseStr(dynamic val) => val?.toString().trim() ?? '';
  static bool _parseBool(dynamic val) =>
      val == true ||
      val?.toString().toLowerCase() == 'true' ||
      val?.toString() == '1';

  static DateTime _parseDate(String rawDate) {
    DateTime? date = DateTime.tryParse(rawDate);
    if (date != null) return date;
    try {
      List<String> parts = rawDate.split(RegExp(r'[-/]'));
      if (parts.length == 3) {
        int year = int.parse(parts[parts[0].length == 4 ? 0 : 2]);
        if (year < 100) year += 2000;
        int m = int.parse(parts[parts[0].length == 4 ? 1 : 0]);
        int d = int.parse(parts[parts[0].length == 4 ? 2 : 1]);
        return DateTime(year, m, d);
      }
    } catch (e) {/* Default to now */}
    return DateTime.now();
  }

  static FlightRecord? _buildFlightFromMap(Map<String, dynamic> rowData,
      Map<String, Map<String, dynamic>> hangarMap) {
    String? rawDate =
        rowData['date']?.toString() ?? rowData['flightdate']?.toString();
    if (rawDate == null || rawDate.isEmpty) return null;

    String tail = _parseStr(
        rowData['aircraftid'] ?? rowData['tail'] ?? rowData['tailnumber']);

    // ForeFlight flight logs don't include the Type! They only include it in the Aircraft Table.
    // So we try to find it in the row, but fallback to our injected Hangar Map if it's missing.
    String type = _parseStr(rowData['equipmenttype'] ??
        rowData['makemodel'] ??
        rowData['aircrafttype'] ??
        rowData['type'] ??
        rowData['aircraftmodel']);
    String engine = 'Piston';
    String aClass = 'ASEL (Airplane Single-Engine Land)';

    if (tail.isNotEmpty && hangarMap.containsKey(tail.toUpperCase())) {
      final ac = hangarMap[tail.toUpperCase()]!;
      if (type.isEmpty) type = ac['typeCode'] ?? '';
      engine = ac['engineType'] ?? 'Piston';
      aClass = ac['aircraftClass'] ?? 'ASEL (Airplane Single-Engine Land)';
    }

    return FlightRecord(
      date: _parseDate(rawDate),
      aircraftId: tail,
      aircraftType: type,
      engineType: engine,
      aircraftClass: aClass,

      // Defaults because these aren't typically tracked outside of the profile
      isComplex: _parseBool(rowData['_injected_complex']),
      isHighPerformance: _parseBool(rowData['_injected_hp']),
      isTAA: _parseBool(rowData['_injected_taa']),

      departure: _parseStr(
          rowData['from'] ?? rowData['departure'] ?? rowData['origin']),
      route: _parseStr(rowData['route']),
      arrival: _parseStr(
          rowData['to'] ?? rowData['arrival'] ?? rowData['destination']),
      distance: _parseDouble(rowData['distance'] ?? rowData['dist']),
      totalTime: _parseDouble(rowData['totaltime'] ??
          rowData['time'] ??
          rowData['total'] ??
          rowData['duration']),
      night: _parseDouble(rowData['night']),
      actualInstrument: _parseDouble(rowData['actualinstrument'] ??
          rowData['actualinst'] ??
          rowData['actual'] ??
          rowData['ifr']),
      simulatedInstrument: _parseDouble(rowData['simulatedinstrument'] ??
          rowData['siminst'] ??
          rowData['simulated'] ??
          rowData['hood']),

      simulator: _parseDouble(rowData['simulatedflight'] ??
          rowData['simulator'] ??
          rowData['sim'] ??
          rowData['groundtrainer']),

      pic: _parseDouble(rowData['pic']),
      sic: _parseDouble(rowData['sic']),
      dualReceived: _parseDouble(
          rowData['dualreceived'] ?? rowData['dualrcvd'] ?? rowData['dual']),
      dualGiven: _parseDouble(rowData['dualgiven'] ??
          rowData['instructor'] ??
          rowData['asinstructor']),
      solo: _parseDouble(rowData['solo']),
      crossCountry: _parseDouble(rowData['crosscountry'] ??
          rowData['xc'] ??
          rowData['crosscountrytime']),
      dualReceivedNight:
          _parseDouble(rowData['dualreceivednight'] ?? rowData['dualnight']),
      picNight: _parseDouble(rowData['picnight']),
      xcNight: _parseDouble(rowData['xcnight']),
      flightRule: _parseStr(rowData['flightrule'] ?? rowData['rules']),
      totalDuty: _parseDouble(rowData['totalduty'] ?? rowData['duty']),

      dayTakeoffs: _parseInt(
          rowData['daytakeoffs'] ?? rowData['dayto'] ?? rowData['takeoffs']),
      dayLandings: _parseInt(rowData['daylandingsfullstop'] ??
          rowData['daylandings'] ??
          rowData['dayldg'] ??
          rowData['landings']),
      nightTakeoffs: _parseInt(rowData['nighttakeoffs'] ?? rowData['nightto']),
      nightLandings: _parseInt(rowData['nightlandingsfullstop'] ??
          rowData['nightlandings'] ??
          rowData['nightldg']),

      approach1: _parseStr(rowData['approach1']),
      approach2: _parseStr(rowData['approach2']),
      approach3: _parseStr(rowData['approach3']),
      holds: _parseInt(rowData['holds'] ?? rowData['holding']),

      remarks: _parseStr(rowData['pilotcomments'] ??
          rowData['remarks'] ??
          rowData['comments']),
    );
  }
}
