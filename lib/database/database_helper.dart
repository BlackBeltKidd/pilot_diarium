import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../core/flight_time.dart';
import '../core/currency_and_audit.dart';
import '../crypto/audit_chain_service.dart';
import '../models/flight_record.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static const int _dbVersion = 2;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('logbook.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  // =======================================================
  // 1. TABLE CREATION & NON-DESTRUCTIVE MIGRATION (v1 -> v2)
  // =======================================================

  Future<void> _onCreate(Database db, int version) async {
    // A. THE MASTER TEMPLATE (The Physics of the Model)
    await db.execute('''
      CREATE TABLE aircraft_models (
        modelCode TEXT PRIMARY KEY,
        aircraftClass TEXT,
        engineType TEXT,
        isComplex INTEGER DEFAULT 0,
        isRetractable INTEGER DEFAULT 0,
        isHighPerf INTEGER DEFAULT 0
      )
    ''');

    // B. THE SPECIFIC AIRFRAME (The Tail Number & Avionics)
    await db.execute('''
      CREATE TABLE aircraft (
        tailNumber TEXT PRIMARY KEY,
        modelCode TEXT,
        isTAA INTEGER DEFAULT 0,
        isFavorite INTEGER DEFAULT 0,
        FOREIGN KEY (modelCode) REFERENCES aircraft_models (modelCode)
      )
    ''');

    // C. THE FLIGHTS TABLE (v2: Legacy decimal cols + exact INTEGER minutes + audit metadata)
    await db.execute('''
      CREATE TABLE flights(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        status TEXT NOT NULL DEFAULT 'COMMITTED',
        supersedesFlightId INTEGER,
        correctionReason TEXT,
        importBatchId TEXT,
        externalSourceId TEXT,
        date TEXT,
        aircraftId TEXT,
        aircraftType TEXT,
        aircraftClass TEXT,
        engineType TEXT,
        isComplex INTEGER,
        isRetractable INTEGER,
        isHighPerformance INTEGER,
        isTAA INTEGER,
        departure TEXT,
        route TEXT,
        arrival TEXT,
        distance REAL,
        totalTime REAL,
        night REAL,
        actualInstrument REAL,
        simulatedInstrument REAL,
        simulator REAL,
        pic REAL,
        sic REAL,
        dualReceived REAL,
        dualGiven REAL,
        solo REAL,
        crossCountry REAL,
        dualReceivedNight REAL,
        picNight REAL,
        xcNight REAL,
        flightRule TEXT,
        totalDuty REAL,
        totalTimeMin INTEGER NOT NULL DEFAULT 0,
        picMin INTEGER NOT NULL DEFAULT 0,
        sicMin INTEGER NOT NULL DEFAULT 0,
        picusMin INTEGER NOT NULL DEFAULT 0,
        crcpMin INTEGER NOT NULL DEFAULT 0,
        nightMin INTEGER NOT NULL DEFAULT 0,
        actualInstMin INTEGER NOT NULL DEFAULT 0,
        simInstMin INTEGER NOT NULL DEFAULT 0,
        simulatorMin INTEGER NOT NULL DEFAULT 0,
        dualReceivedMin INTEGER NOT NULL DEFAULT 0,
        dualGivenMin INTEGER NOT NULL DEFAULT 0,
        soloMin INTEGER NOT NULL DEFAULT 0,
        xcAllMin INTEGER NOT NULL DEFAULT 0,
        xc50nmMin INTEGER NOT NULL DEFAULT 0,
        totalDutyMin INTEGER NOT NULL DEFAULT 0,
        dayTakeoffs INTEGER,
        dayLandings INTEGER,
        nightTakeoffs INTEGER,
        nightLandings INTEGER,
        approach1 TEXT,
        approach2 TEXT,
        approach3 TEXT,
        holds INTEGER,
        isIpc INTEGER NOT NULL DEFAULT 0,
        isFlightReview INTEGER NOT NULL DEFAULT 0,
        remarks TEXT,
        diaryReflection TEXT,
        extraFieldsJson TEXT NOT NULL DEFAULT '{}',
        auditWarningsJson TEXT NOT NULL DEFAULT '[]',
        hobbsStart REAL,
        hobbsEnd REAL,
        tachStart REAL,
        tachEnd REAL,
        instructorName TEXT,
        instructorCertificate TEXT,
        instructorSignaturePath TEXT,
        approachType TEXT,
        isSimulatedFlight INTEGER,
        blockOut TEXT,
        blockIn TEXT,
        simulatorType TEXT,
        FOREIGN KEY (aircraftId) REFERENCES aircraft (tailNumber)
      )
    ''');

    // D. ENDORSEMENTS TABLE
    await db.execute('''
      CREATE TABLE endorsements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        typeTitle TEXT,
        fullText TEXT,
        studentName TEXT,
        studentCert TEXT,
        aircraft TEXT,
        instructorName TEXT,
        cfiNumber TEXT,
        date TEXT,
        signaturePath TEXT,
        scanImagePath TEXT
      )
    ''');

    await _createV2SupportingTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.transaction((txn) async {
        // 1. Safely add v2 columns to existing flights table (idempotent)
        final existingCols = (await txn.rawQuery('PRAGMA table_info(flights)'))
            .map((row) => row['name'].toString())
            .toSet();

        const Map<String, String> v2Columns = {
          'status': "TEXT NOT NULL DEFAULT 'COMMITTED'",
          'supersedesFlightId': 'INTEGER',
          'correctionReason': 'TEXT',
          'importBatchId': 'TEXT',
          'externalSourceId': 'TEXT',
          'totalTimeMin': 'INTEGER NOT NULL DEFAULT 0',
          'picMin': 'INTEGER NOT NULL DEFAULT 0',
          'sicMin': 'INTEGER NOT NULL DEFAULT 0',
          'picusMin': 'INTEGER NOT NULL DEFAULT 0',
          'crcpMin': 'INTEGER NOT NULL DEFAULT 0',
          'nightMin': 'INTEGER NOT NULL DEFAULT 0',
          'actualInstMin': 'INTEGER NOT NULL DEFAULT 0',
          'simInstMin': 'INTEGER NOT NULL DEFAULT 0',
          'simulatorMin': 'INTEGER NOT NULL DEFAULT 0',
          'dualReceivedMin': 'INTEGER NOT NULL DEFAULT 0',
          'dualGivenMin': 'INTEGER NOT NULL DEFAULT 0',
          'soloMin': 'INTEGER NOT NULL DEFAULT 0',
          'xcAllMin': 'INTEGER NOT NULL DEFAULT 0',
          'xc50nmMin': 'INTEGER NOT NULL DEFAULT 0',
          'totalDutyMin': 'INTEGER NOT NULL DEFAULT 0',
          'isIpc': 'INTEGER NOT NULL DEFAULT 0',
          'isFlightReview': 'INTEGER NOT NULL DEFAULT 0',
          'diaryReflection': 'TEXT',
          'extraFieldsJson': "TEXT NOT NULL DEFAULT '{}'",
          'auditWarningsJson': "TEXT NOT NULL DEFAULT '[]'",
        };

        for (final entry in v2Columns.entries) {
          if (!existingCols.contains(entry.key)) {
            await txn.execute(
              'ALTER TABLE flights ADD COLUMN ${entry.key} ${entry.value}',
            );
          }
        }

        // 2. Create v2 supporting tables
        await _createV2SupportingTables(txn);

        // 3. Backfill exact integer minutes & audit findings for all v1 flights
        final existingFlights = await txn.query('flights', orderBy: 'id ASC');
        for (final row in existingFlights) {
          final mutable = Map<String, dynamic>.from(row);
          final backfill = _computeMinuteColumnsFromRow(mutable);
          mutable.addAll(backfill);

          final findings = RegulatoryEngine.auditFlight(mutable);
          backfill['auditWarningsJson'] =
              jsonEncode(findings.map((f) => f.toJson()).toList());

          await txn.update(
            'flights',
            backfill,
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }

        // 4. Record migration genesis checkpoint in audit_chain
        await _appendAuditChain(
          txn,
          entityType: 'CHECKPOINT',
          entityId: 'MIGRATION_V1_TO_V2',
          action: 'MIGRATE',
          payload: {
            'migratedFlightCount': existingFlights.length,
            'schemaVersion': 2,
          },
        );
      });
    }
  }

  Future<void> _createV2SupportingTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS import_batches (
        id TEXT PRIMARY KEY,
        sourceSystem TEXT NOT NULL,
        sourceFilename TEXT,
        rowCount INTEGER NOT NULL DEFAULT 0,
        sourceTotalMin INTEGER,
        importedTotalMin INTEGER,
        createdAtUtc TEXT NOT NULL,
        rolledBackAtUtc TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS approaches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        flightId INTEGER NOT NULL,
        airportIcao TEXT NOT NULL,
        approachType TEXT NOT NULL,
        runway TEXT,
        count INTEGER NOT NULL DEFAULT 1,
        comments TEXT,
        FOREIGN KEY (flightId) REFERENCES flights (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS weather_snapshots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        flightId INTEGER NOT NULL,
        stationIcao TEXT NOT NULL,
        phase TEXT NOT NULL,
        observedUtc TEXT NOT NULL,
        rawMetar TEXT,
        rawTaf TEXT,
        flightCategory TEXT,
        crosswindKt INTEGER,
        FOREIGN KEY (flightId) REFERENCES flights (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_chain (
        seqNo INTEGER PRIMARY KEY AUTOINCREMENT,
        entityType TEXT NOT NULL,
        entityId TEXT NOT NULL,
        action TEXT NOT NULL,
        prevHash TEXT NOT NULL,
        payloadCanonicalJson TEXT NOT NULL,
        eventHash TEXT NOT NULL UNIQUE,
        createdAtUtc TEXT NOT NULL
      )
    ''');
  }

  // =======================================================
  // 2. HELPER METHODS (EXACT INTEGER MINUTES + AUDIT)
  // =======================================================

  Map<String, dynamic> _computeMinuteColumnsFromRow(Map<String, dynamic> row) {
    final totalMin = FlightTime.parseToMinutes(row['totalTime']);
    final picMin = FlightTime.parseToMinutes(row['pic']);
    final sicMin = FlightTime.parseToMinutes(row['sic']);
    final nightMin = FlightTime.parseToMinutes(row['night']);
    final actualInstMin = FlightTime.parseToMinutes(row['actualInstrument']);
    final simInstMin = FlightTime.parseToMinutes(row['simulatedInstrument']);
    final simulatorMin = FlightTime.parseToMinutes(row['simulator']);
    final dualRcvdMin = FlightTime.parseToMinutes(row['dualReceived']);
    final dualGivenMin = FlightTime.parseToMinutes(row['dualGiven']);
    final soloMin = FlightTime.parseToMinutes(row['solo']);
    final xcAllMin = FlightTime.parseToMinutes(row['crossCountry']);
    final dist = double.tryParse(row['distance']?.toString() ?? '0') ?? 0.0;
    final xc50nmMin = (dist >= 50.0 || dist == 0.0) ? xcAllMin : 0;
    final dutyMin = FlightTime.parseToMinutes(row['totalDuty']);
    final remarksUpper = (row['remarks']?.toString() ?? '').toUpperCase();

    return {
      'totalTimeMin': totalMin,
      'picMin': picMin,
      'sicMin': sicMin,
      'nightMin': nightMin,
      'actualInstMin': actualInstMin,
      'simInstMin': simInstMin,
      'simulatorMin': simulatorMin,
      'dualReceivedMin': dualRcvdMin,
      'dualGivenMin': dualGivenMin,
      'soloMin': soloMin,
      'xcAllMin': xcAllMin,
      'xc50nmMin': xc50nmMin,
      'totalDutyMin': dutyMin,
      'isIpc': (row['isIpc'] == 1 || remarksUpper.contains('IPC')) ? 1 : 0,
      'isFlightReview': (row['isFlightReview'] == 1 ||
              remarksUpper.contains('BFR') ||
              remarksUpper.contains('FLIGHT REVIEW'))
          ? 1
          : 0,
    };
  }

  Map<String, dynamic> _flightToMap(
    FlightRecord flight, {
    String status = 'COMMITTED',
    String? importBatchId,
    String? externalSourceId,
    String? correctionReason,
    Map<String, dynamic>? extraFields,
  }) {
    final map = <String, dynamic>{
      'status': status,
      if (importBatchId != null) 'importBatchId': importBatchId,
      if (externalSourceId != null) 'externalSourceId': externalSourceId,
      if (correctionReason != null) 'correctionReason': correctionReason,
      'date': flight.date.toIso8601String(),
      'aircraftId': flight.aircraftId,
      'aircraftType': flight.aircraftType,
      'aircraftClass': flight.aircraftClass,
      'engineType': flight.engineType,
      'isRetractable': flight.isRetractable ? 1 : 0,
      'isComplex': flight.isComplex ? 1 : 0,
      'isHighPerformance': flight.isHighPerformance ? 1 : 0,
      'isTAA': flight.isTAA ? 1 : 0,
      'departure': flight.departure,
      'route': flight.route,
      'arrival': flight.arrival,
      'distance': flight.distance,
      'totalTime': flight.totalTime,
      'night': flight.night,
      'actualInstrument': flight.actualInstrument,
      'simulatedInstrument': flight.simulatedInstrument,
      'simulator': flight.simulator,
      'pic': flight.pic,
      'sic': flight.sic,
      'dualReceived': flight.dualReceived,
      'dualGiven': flight.dualGiven,
      'solo': flight.solo,
      'crossCountry': flight.crossCountry,
      'dualReceivedNight': flight.dualReceivedNight,
      'picNight': flight.picNight,
      'xcNight': flight.xcNight,
      'flightRule': flight.flightRule,
      'totalDuty': flight.totalDuty,
      'dayTakeoffs': flight.dayTakeoffs,
      'dayLandings': flight.dayLandings,
      'nightTakeoffs': flight.nightTakeoffs,
      'nightLandings': flight.nightLandings,
      'approach1': flight.approach1,
      'approach2': flight.approach2,
      'approach3': flight.approach3,
      'holds': flight.holds,
      'remarks': flight.remarks,
      'extraFieldsJson': jsonEncode(extraFields ?? const <String, dynamic>{}),
      'hobbsStart': flight.hobbsStart,
      'hobbsEnd': flight.hobbsEnd,
      'tachStart': flight.tachStart,
      'tachEnd': flight.tachEnd,
      'instructorName': flight.instructorName,
      'instructorCertificate': flight.instructorCertificate,
      'instructorSignaturePath': flight.instructorSignaturePath,
      'approachType': flight.approachType,
      'isSimulatedFlight': flight.isSimulatedFlight ? 1 : 0,
      'blockOut': flight.blockOut,
      'blockIn': flight.blockIn,
      'simulatorType': flight.simulatorType,
    };

    map.addAll(_computeMinuteColumnsFromRow(map));
    final findings = RegulatoryEngine.auditFlight(map);
    map['auditWarningsJson'] =
        jsonEncode(findings.map((f) => f.toJson()).toList());

    return map;
  }

  Future<void> _appendAuditChain(
    DatabaseExecutor db, {
    required String entityType,
    required String entityId,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    final lastRows = await db.query(
      'audit_chain',
      columns: ['eventHash'],
      orderBy: 'seqNo DESC',
      limit: 1,
    );
    final prevHash = lastRows.isNotEmpty
        ? lastRows.first['eventHash'].toString()
        : AuditChainService.genesisHash;

    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final envelope = <String, dynamic>{
      'action': action,
      'entityId': entityId,
      'entityType': entityType,
      'payload': payload,
      'timestampUtc': nowUtc,
    };

    final next = AuditChainService.buildNextEntry(
      prevHash: prevHash,
      payload: envelope,
    );

    await db.insert('audit_chain', {
      'entityType': entityType,
      'entityId': entityId,
      'action': action,
      'prevHash': prevHash,
      'payloadCanonicalJson': next.canonicalJson,
      'eventHash': next.eventHash,
      'createdAtUtc': nowUtc,
    });
  }

  // =======================================================
  // 3. AIRCRAFT HANGAR METHODS
  // =======================================================

  Future<void> insertOrUpdateModel(Map<String, dynamic> modelData) async {
    final db = await instance.database;
    await db.insert(
      'aircraft_models',
      modelData,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getAllModels() async {
    final db = await instance.database;
    return await db.query('aircraft_models', orderBy: 'modelCode ASC');
  }

  Future<void> insertOrUpdateTail(Map<String, dynamic> tailData) async {
    final db = await instance.database;
    await db.insert(
      'aircraft',
      tailData,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getFullHangar() async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT 
        a.tailNumber AS id, 
        a.isTAA, 
        a.isFavorite,
        m.modelCode AS type, 
        m.aircraftClass AS class, 
        m.engineType, 
        m.isComplex, 
        m.isRetractable, 
        m.isHighPerf
      FROM aircraft a
      JOIN aircraft_models m ON a.modelCode = m.modelCode
      ORDER BY a.tailNumber ASC
    ''');
  }

  Future<List<Map<String, dynamic>>> getAllAircraft() async {
    final db = await instance.database;
    return await db.query('aircraft', orderBy: 'tailNumber ASC');
  }

  // =======================================================
  // 4. FLIGHT METHODS (WITH AUDIT CHAIN, HANGAR & CLOUD SYNC)
  // =======================================================

  Future<void> _ensureAircraftExists(
    String tailNumber,
    String? modelCode,
  ) async {
    final cleanTail = tailNumber.trim().toUpperCase();
    if (cleanTail.isEmpty) return;

    final db = await instance.database;
    final safeModel = (modelCode != null && modelCode.trim().isNotEmpty)
        ? modelCode.trim().toUpperCase()
        : 'UNKNOWN';

    await db.insert(
      'aircraft_models',
      {
        'modelCode': safeModel,
        'aircraftClass': 'ASEL (Airplane Single-Engine Land)',
        'engineType': 'Piston',
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    await db.insert(
      'aircraft',
      {
        'tailNumber': cleanTail,
        'modelCode': safeModel,
        'isTAA': 0,
        'isFavorite': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<int> insertFlight(
    FlightRecord flight, {
    String status = 'COMMITTED',
    String? importBatchId,
    String? externalSourceId,
    Map<String, dynamic>? extraFields,
    bool syncToCloud = true,
  }) async {
    final db = await instance.database;

    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    final map = _flightToMap(
      flight,
      status: status,
      importBatchId: importBatchId,
      externalSourceId: externalSourceId,
      extraFields: extraFields,
    );

    final int newId = await db.transaction((txn) async {
      final id = await txn.insert('flights', map);
      await _appendAuditChain(
        txn,
        entityType: 'FLIGHT',
        entityId: id.toString(),
        action: importBatchId != null ? 'IMPORT' : 'CREATE',
        payload: map,
      );
      return id;
    });

    if (syncToCloud) {
      _syncFlightMapToCloud(map, newId);
    }

    return newId;
  }

  Future<int> updateFlight(
    FlightRecord flight, {
    String? correctionReason,
  }) async {
    final db = await instance.database;

    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    final existingRows = await db.query(
      'flights',
      where: 'id = ?',
      whereArgs: [flight.id],
      limit: 1,
    );
    final wasSigned = existingRows.isNotEmpty &&
        (existingRows.first['instructorSignaturePath']?.toString().isNotEmpty ??
            false);

    final map = _flightToMap(
      flight,
      correctionReason: correctionReason ??
          (wasSigned ? 'Signed entry modified (AC 120-78B audit)' : null),
    );

    final int rowsAffected = await db.transaction((txn) async {
      final affected = await txn.update(
        'flights',
        map,
        where: 'id = ?',
        whereArgs: [flight.id],
      );
      if (affected > 0 && flight.id != null) {
        await _appendAuditChain(
          txn,
          entityType: 'FLIGHT',
          entityId: flight.id.toString(),
          action: wasSigned ? 'SUPERSEDE_SIGNED' : 'UPDATE',
          payload: map,
        );
      }
      return affected;
    });

    if (rowsAffected > 0 && flight.id != null) {
      _syncFlightMapToCloud(map, flight.id!);
    }

    return rowsAffected;
  }

  Future<List<Map<String, dynamic>>> getAllFlightsRaw() async {
    final db = await instance.database;
    return await db.query(
      'flights',
      where: "status IS NULL OR status != 'SUPERSEDED'",
      orderBy: 'date DESC',
    );
  }

  Future<int> deleteFlight(int id) async {
    final db = await instance.database;

    final existing = await db.query(
      'flights',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    final int rowsAffected = await db.transaction((txn) async {
      final affected = await txn.delete(
        'flights',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (affected > 0) {
        await _appendAuditChain(
          txn,
          entityType: 'FLIGHT',
          entityId: id.toString(),
          action: 'DELETE',
          payload: existing.isNotEmpty
              ? Map<String, dynamic>.from(existing.first)
              : {'id': id},
        );
      }
      return affected;
    });

    if (rowsAffected > 0) {
      _deleteFlightFromCloud(id);
    }

    return rowsAffected;
  }

  // =======================================================
  // 5. AUDIT CHAIN, DUPLICATE GUARD & IMPORT BATCH UNDO
  // =======================================================

  Future<AuditChainVerification> verifyAuditChain() async {
    final db = await instance.database;
    final rows = await db.query('audit_chain', orderBy: 'seqNo ASC');
    return AuditChainService.verifyChain(rows);
  }

  Future<List<Map<String, dynamic>>> getFlightsNeedingReview() async {
    final db = await instance.database;
    return await db.query(
      'flights',
      where:
          "(status IS NULL OR status != 'SUPERSEDED') AND auditWarningsJson IS NOT NULL AND auditWarningsJson != '[]'",
      orderBy: 'date DESC',
    );
  }

  /// Deterministic duplicate detector matching date, tail, route, and total time (+/- 6 min).
  Future<bool> hasDuplicateFlight({
    required String isoDatePrefix,
    required String aircraftId,
    required String departure,
    required String arrival,
    required int totalTimeMin,
  }) async {
    final db = await instance.database;
    final matches = await db.rawQuery(
      '''
      SELECT id FROM flights
      WHERE (status IS NULL OR status != 'SUPERSEDED')
        AND substr(date, 1, 10) = ?
        AND UPPER(TRIM(aircraftId)) = ?
        AND UPPER(TRIM(departure)) = ?
        AND UPPER(TRIM(arrival)) = ?
        AND ABS(totalTimeMin - ?) <= 6
      LIMIT 1
      ''',
      [
        isoDatePrefix,
        aircraftId.trim().toUpperCase(),
        departure.trim().toUpperCase(),
        arrival.trim().toUpperCase(),
        totalTimeMin,
      ],
    );
    return matches.isNotEmpty;
  }

  Future<void> recordImportBatch({
    required String batchId,
    required String sourceSystem,
    String? sourceFilename,
    required int rowCount,
    int? sourceTotalMin,
    int? importedTotalMin,
  }) async {
    final db = await instance.database;
    await db.insert(
      'import_batches',
      {
        'id': batchId,
        'sourceSystem': sourceSystem,
        'sourceFilename': sourceFilename,
        'rowCount': rowCount,
        'sourceTotalMin': sourceTotalMin,
        'importedTotalMin': importedTotalMin,
        'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getImportBatches() async {
    final db = await instance.database;
    return await db.query(
      'import_batches',
      where: 'rolledBackAtUtc IS NULL',
      orderBy: 'createdAtUtc DESC',
    );
  }

  Future<int> rollbackImportBatch(String batchId) async {
    final db = await instance.database;
    final nowUtc = DateTime.now().toUtc().toIso8601String();

    final rowsToDelete = await db.query(
      'flights',
      columns: ['id'],
      where: 'importBatchId = ?',
      whereArgs: [batchId],
    );

    final int deletedCount = await db.transaction((txn) async {
      final count = await txn.delete(
        'flights',
        where: 'importBatchId = ?',
        whereArgs: [batchId],
      );
      await txn.update(
        'import_batches',
        {'rolledBackAtUtc': nowUtc},
        where: 'id = ?',
        whereArgs: [batchId],
      );
      await _appendAuditChain(
        txn,
        entityType: 'IMPORT_BATCH',
        entityId: batchId,
        action: 'ROLLBACK_BATCH',
        payload: {'batchId': batchId, 'deletedFlights': count},
      );
      return count;
    });

    for (final row in rowsToDelete) {
      final id = int.tryParse(row['id'].toString());
      if (id != null) {
        await _deleteFlightFromCloud(id);
      }
    }

    return deletedCount;
  }

  // =======================================================
  // 6. ANALYTICS & EXACT-MINUTE TOTALS ENGINE
  // =======================================================

  Future<Map<String, dynamic>> getFlightTotals() async {
    final db = await instance.database;
    final List<Map<String, dynamic>> result = await db.rawQuery('''
      SELECT 
        SUM(totalTimeMin) as totalTimeMin,
        SUM(picMin) as picMin,
        SUM(sicMin) as sicMin,
        SUM(actualInstMin) as actualInstMin,
        SUM(simInstMin) as simInstMin,
        SUM(nightMin) as nightMin,
        SUM(xcAllMin) as xcAllMin,
        SUM(dualGivenMin) as dualGivenMin,
        SUM(dualReceivedMin) as dualReceivedMin,
        SUM(totalTime) as totalTime,
        SUM(pic) as pic,
        SUM(actualInstrument) as actualInstrument,
        SUM(simulatedInstrument) as simulatedInstrument,
        SUM(night) as night,
        SUM(crossCountry) as crossCountry,
        SUM(dualGiven) as dualGiven,
        SUM(dualReceived) as dualReceived
      FROM flights
      WHERE status IS NULL OR status != 'SUPERSEDED'
    ''');
    return result.isNotEmpty ? result.first : {};
  }

  Future<Map<String, double>> getDashboardStats() async {
    final db = await instance.database;

    final result = await db.rawQuery('''
      SELECT 
        IFNULL(SUM(picMin), 0) as pic_min,
        IFNULL(SUM(sicMin), 0) as sic_min,
        IFNULL(SUM(dualReceivedMin), 0) as dual_received_min,
        IFNULL(SUM(dualGivenMin), 0) as dual_given_min,
        IFNULL(SUM(nightMin), 0) as night_min,
        IFNULL(SUM(actualInstMin), 0) as actual_inst_min,
        IFNULL(SUM(simInstMin), 0) as sim_inst_min,
        IFNULL(SUM(totalTimeMin), 0) as total_time_min
      FROM flights
      WHERE status IS NULL OR status != 'SUPERSEDED'
    ''');

    if (result.isNotEmpty) {
      final row = result.first;
      return {
        'pic':
            FlightTime.minutesToDecimalDouble((row['pic_min'] as num).toInt()),
        'sic':
            FlightTime.minutesToDecimalDouble((row['sic_min'] as num).toInt()),
        'dual_received': FlightTime.minutesToDecimalDouble(
            (row['dual_received_min'] as num).toInt()),
        'dual_given': FlightTime.minutesToDecimalDouble(
            (row['dual_given_min'] as num).toInt()),
        'night': FlightTime.minutesToDecimalDouble(
            (row['night_min'] as num).toInt()),
        'actual_inst': FlightTime.minutesToDecimalDouble(
            (row['actual_inst_min'] as num).toInt()),
        'sim_inst': FlightTime.minutesToDecimalDouble(
            (row['sim_inst_min'] as num).toInt()),
        'total_time': FlightTime.minutesToDecimalDouble(
            (row['total_time_min'] as num).toInt()),
      };
    }

    return {
      'pic': 0.0,
      'sic': 0.0,
      'dual_received': 0.0,
      'dual_given': 0.0,
      'night': 0.0,
      'actual_inst': 0.0,
      'sim_inst': 0.0,
      'total_time': 0.0,
    };
  }

  // =======================================================
  // 7. UTILITIES
  // =======================================================

  Future<bool> backupDatabase() async {
    try {
      final dbFolder = await getDatabasesPath();
      final path = join(dbFolder, 'logbook.db');
      final file = File(path);

      if (await file.exists()) {
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(path)],
            text: "Pilot's Diarium SQLite Backup",
            subject: 'My Logbook Backup',
          ),
        );

        return result.status == ShareResultStatus.success;
      } else {
        throw Exception('Database file not found at: $path');
      }
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  Future<void> ensureEndorsementsTableExists() async {
    final db = await instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS endorsements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        typeTitle TEXT,
        fullText TEXT,
        studentName TEXT,
        studentCert TEXT,
        aircraft TEXT,
        instructorName TEXT,
        cfiNumber TEXT,
        date TEXT,
        signaturePath TEXT,
        scanImagePath TEXT
      )
    ''');
  }

  Future<void> ensureFratTableExists() async {
    final db = await instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS frat_assessments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        assessedAtUtc TEXT NOT NULL,
        destinationIcao TEXT,
        aircraftType TEXT,
        pilotScore INTEGER NOT NULL,
        aircraftScore INTEGER NOT NULL,
        environmentScore INTEGER NOT NULL,
        externalPressureScore INTEGER NOT NULL,
        totalScore INTEGER NOT NULL,
        riskBand TEXT NOT NULL,
        rawMetar TEXT,
        breachedMinimumsJson TEXT NOT NULL DEFAULT '[]',
        mitigationsText TEXT
      )
    ''');
  }

  Future<int> insertFratAssessment(Map<String, dynamic> data) async {
    await ensureFratTableExists();
    final db = await instance.database;
    return await db.insert('frat_assessments', data);
  }

  Future<List<Map<String, dynamic>>> getRecentFratAssessments(
      {int limit = 10}) async {
    await ensureFratTableExists();
    final db = await instance.database;
    return await db.query(
      'frat_assessments',
      orderBy: 'id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getWeatherSnapshotsForFlight(
      int flightId) async {
    final db = await instance.database;
    return await db.query(
      'weather_snapshots',
      where: 'flightId = ?',
      whereArgs: [flightId],
      orderBy: 'id ASC',
    );
  }

  Future<int> updateDiaryReflection(int flightId, String reflection) async {
    final db = await instance.database;
    return await db.update(
      'flights',
      {'diaryReflection': reflection},
      where: 'id = ?',
      whereArgs: [flightId],
    );
  }

  Future<void> ensureFlightTracksTableExists() async {
    final db = await instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS flight_tracks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        flightId INTEGER NOT NULL UNIQUE,
        sourceFormat TEXT NOT NULL,
        fileName TEXT,
        pointCount INTEGER NOT NULL DEFAULT 0,
        distanceNm REAL NOT NULL DEFAULT 0.0,
        maxAltitudeFt REAL NOT NULL DEFAULT 0.0,
        maxSpeedKt REAL NOT NULL DEFAULT 0.0,
        durationMin INTEGER NOT NULL DEFAULT 0,
        warningNote TEXT,
        pointsJson TEXT NOT NULL,
        importedAtUtc TEXT NOT NULL,
        FOREIGN KEY (flightId) REFERENCES flights (id) ON DELETE CASCADE
      )
    ''');
  }

  Future<int> saveFlightTrack(Map<String, dynamic> trackData) async {
    await ensureFlightTracksTableExists();
    final db = await instance.database;
    return await db.insert(
      'flight_tracks',
      trackData,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> getFlightTrack(int flightId) async {
    await ensureFlightTracksTableExists();
    final db = await instance.database;
    final rows = await db.query(
      'flight_tracks',
      where: 'flightId = ?',
      whereArgs: [flightId],
      limit: 1,
    );
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<int> deleteFlightTrack(int flightId) async {
    await ensureFlightTracksTableExists();
    final db = await instance.database;
    return await db.delete(
      'flight_tracks',
      where: 'flightId = ?',
      whereArgs: [flightId],
    );
  }

  Future<void> closeDB() async {
    final db = await instance.database;
    await db.close();
    _database = null;
  }

  // =======================================================
  // 8. FIREBASE CLOUD SYNC ENGINE
  // =======================================================

  Future<void> _syncFlightMapToCloud(
    Map<String, dynamic> flightMap,
    int flightId,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return;

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('flights')
          .doc(flightId.toString());

      final data = Map<String, dynamic>.from(flightMap)..['id'] = flightId;
      await docRef.set(data, SetOptions(merge: true));
      debugPrint('Cloud Sync: Flight $flightId saved.');
    } catch (e) {
      debugPrint('Cloud Sync Error (Save): $e');
    }
  }

  Future<void> _deleteFlightFromCloud(int flightId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return;

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('flights')
          .doc(flightId.toString());

      await docRef.delete();
      debugPrint('Cloud Sync: Flight $flightId deleted.');
    } catch (e) {
      debugPrint('Cloud Sync Error (Delete): $e');
    }
  }

  Future<void> restoreDataFromCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;

    final db = await instance.database;
    final userDoc =
        FirebaseFirestore.instance.collection('users').doc(user.uid);

    try {
      // 1. Restore Master Models first (parent table)
      final modelSnap = await userDoc.collection('models').get();
      for (final doc in modelSnap.docs) {
        final modelData = Map<String, dynamic>.from(doc.data());
        modelData['modelCode'] ??= doc.id;
        await db.insert(
          'aircraft_models',
          modelData,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // 2. Restore Specific Airframes (TAA, favorites, etc.)
      final aircraftSnap = await userDoc.collection('aircraft').get();
      for (final doc in aircraftSnap.docs) {
        final acData = Map<String, dynamic>.from(doc.data());
        final tail = (acData['tailNumber'] ?? doc.id).toString().toUpperCase();
        final model =
            (acData['modelCode'] ?? 'UNKNOWN').toString().toUpperCase();
        acData['tailNumber'] = tail;
        acData['modelCode'] = model;

        await _ensureAircraftExists(tail, model);
        await db.insert(
          'aircraft',
          acData,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // 3. Restore Flights (backfilling integer minutes if cloud doc is from v1)
      final validCols = (await db.rawQuery('PRAGMA table_info(flights)'))
          .map((r) => r['name'].toString())
          .toSet();

      final flightSnap = await userDoc.collection('flights').get();
      for (final doc in flightSnap.docs) {
        final flightData = Map<String, dynamic>.from(doc.data());
        flightData['id'] ??= int.tryParse(doc.id);

        if (flightData['totalTimeMin'] == null) {
          flightData.addAll(_computeMinuteColumnsFromRow(flightData));
        }
        flightData['status'] ??= 'COMMITTED';
        flightData['extraFieldsJson'] ??= '{}';
        if (flightData['auditWarningsJson'] == null) {
          final findings = RegulatoryEngine.auditFlight(flightData);
          flightData['auditWarningsJson'] =
              jsonEncode(findings.map((f) => f.toJson()).toList());
        }

        final tailNumber = flightData['aircraftId']?.toString() ?? '';
        final type = flightData['aircraftType']?.toString() ?? '';
        if (tailNumber.isNotEmpty) {
          await _ensureAircraftExists(tailNumber, type);
        }

        final sanitized = Map<String, dynamic>.fromEntries(
          flightData.entries.where((e) => validCols.contains(e.key)),
        );

        await db.insert(
          'flights',
          sanitized,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    } catch (e) {
      debugPrint('CRITICAL: Failed to restore from cloud - $e');
    }
  }

  Future<void> pushLocalFlightsToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;

    final db = await instance.database;
    final firestore = FirebaseFirestore.instance;

    try {
      WriteBatch batch = firestore.batch();
      int count = 0;

      // 1. Push Master Models
      final localModels = await db.query('aircraft_models');
      for (final model in localModels) {
        final docId = model['modelCode'].toString();
        final docRef = firestore
            .collection('users')
            .doc(user.uid)
            .collection('models')
            .doc(docId);
        batch.set(docRef, model, SetOptions(merge: true));
        count++;
        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      // 2. Push Aircraft (Fleet)
      final localAircraft = await db.query('aircraft');
      for (final aircraft in localAircraft) {
        final docId = (aircraft['tailNumber'] ?? aircraft['id']).toString();
        final docRef = firestore
            .collection('users')
            .doc(user.uid)
            .collection('aircraft')
            .doc(docId);
        batch.set(docRef, aircraft, SetOptions(merge: true));
        count++;
        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      // 3. Push Flights
      final localFlights = await db.query('flights');
      for (final flight in localFlights) {
        final docId = flight['id'].toString();
        final docRef = firestore
            .collection('users')
            .doc(user.uid)
            .collection('flights')
            .doc(docId);
        batch.set(docRef, flight, SetOptions(merge: true));
        count++;
        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      if (count % 500 != 0) {
        await batch.commit();
      }

      debugPrint(
        'Successfully batch-pushed $count items (models, aircraft & flights) to the cloud!',
      );
    } catch (e) {
      debugPrint('CRITICAL: Failed to push to cloud - $e');
    }
  }

  Future<void> syncModelsToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      debugPrint('Sync Aborted: User is not logged in.');
      return;
    }

    try {
      final db = await database;
      final localModels = await db.query('aircraft_models');

      if (localModels.isEmpty) {
        debugPrint('Sync Skipped: No models to upload.');
        return;
      }

      final firestore = FirebaseFirestore.instance;
      WriteBatch batch = firestore.batch();
      int count = 0;

      for (final model in localModels) {
        final docId = model['modelCode'].toString();
        final docRef = firestore
            .collection('users')
            .doc(user.uid)
            .collection('models')
            .doc(docId);

        batch.set(docRef, model, SetOptions(merge: true));
        count++;
        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      if (count % 500 != 0) {
        await batch.commit();
      }

      debugPrint('Success: $count models synced to the cloud!');
    } catch (e) {
      debugPrint('CRITICAL ERROR: Failed to sync models to cloud - $e');
    }
  }
}
