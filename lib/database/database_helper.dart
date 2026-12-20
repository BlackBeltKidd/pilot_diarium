import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/flight_record.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('logbook.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(path, version: 1, onCreate: _onCreate);
  }

  // =======================================================
  // 1. TABLE CREATION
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

    // C. THE FLIGHTS TABLE
    await db.execute('''
      CREATE TABLE flights(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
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
        dayTakeoffs INTEGER,
        dayLandings INTEGER,
        nightTakeoffs INTEGER,
        nightLandings INTEGER,
        approach1 TEXT,
        approach2 TEXT,
        approach3 TEXT,
        holds INTEGER,
        remarks TEXT,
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
  }

  // =======================================================
  // 2. HELPER METHODS
  // =======================================================

  Map<String, dynamic> _flightToMap(FlightRecord flight) {
    return {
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
  }

  // =======================================================
  // 3. AIRCRAFT HANGAR METHODS
  // =======================================================

  Future<void> insertOrUpdateModel(Map<String, dynamic> modelData) async {
    final db = await instance.database;
    await db.insert('aircraft_models', modelData,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getAllModels() async {
    final db = await instance.database;
    return await db.query('aircraft_models', orderBy: 'modelCode ASC');
  }

  Future<void> insertOrUpdateTail(Map<String, dynamic> tailData) async {
    final db = await instance.database;
    await db.insert('aircraft', tailData,
        conflictAlgorithm: ConflictAlgorithm.replace);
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
  // 4. FLIGHT METHODS (WITH HANGAR CATCHER & CLOUD SYNC)
  // =======================================================

  /// Ensures the tail number and parent model exist before saving a flight.
  Future<void> _ensureAircraftExists(
      String tailNumber, String? modelCode) async {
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

  Future<int> insertFlight(FlightRecord flight) async {
    final db = await instance.database;

    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    int newId = await db.insert('flights', _flightToMap(flight));
    _syncFlightToCloud(flight, newId);

    return newId;
  }

  Future<int> updateFlight(FlightRecord flight) async {
    final db = await instance.database;

    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    int rowsAffected = await db.update(
      'flights',
      _flightToMap(flight),
      where: 'id = ?',
      whereArgs: [flight.id],
    );

    if (rowsAffected > 0 && flight.id != null) {
      _syncFlightToCloud(flight, flight.id!);
    }

    return rowsAffected;
  }

  Future<List<Map<String, dynamic>>> getAllFlightsRaw() async {
    final db = await instance.database;
    return await db.query('flights', orderBy: 'date DESC');
  }

  Future<int> deleteFlight(int id) async {
    final db = await instance.database;

    int rowsAffected =
        await db.delete('flights', where: 'id = ?', whereArgs: [id]);

    if (rowsAffected > 0) {
      _deleteFlightFromCloud(id);
    }

    return rowsAffected;
  }

  Future<Map<String, dynamic>> getFlightTotals() async {
    final db = await instance.database;
    final List<Map<String, dynamic>> result = await db.rawQuery('''
      SELECT 
        SUM(totalTime) as totalTime, SUM(pic) as pic, SUM(actualInstrument) as actualInstrument,
        SUM(simulatedInstrument) as simulatedInstrument, SUM(night) as night,
        SUM(crossCountry) as crossCountry, SUM(dualGiven) as dualGiven, SUM(dualReceived) as dualReceived
      FROM flights
    ''');
    return result.isNotEmpty ? result.first : {};
  }

  // =======================================================
  // 5. ANALYTICS ENGINE
  // =======================================================
  Future<Map<String, double>> getDashboardStats() async {
    final db = await instance.database;

    final result = await db.rawQuery('''
      SELECT 
        IFNULL(SUM(pic), 0.0) as pic,
        IFNULL(SUM(sic), 0.0) as sic,
        IFNULL(SUM(dualReceived), 0.0) as dual_received,
        IFNULL(SUM(dualGiven), 0.0) as dual_given,
        IFNULL(SUM(night), 0.0) as night,
        IFNULL(SUM(actualInstrument), 0.0) as actual_inst,
        IFNULL(SUM(simulatedInstrument), 0.0) as sim_inst,
        IFNULL(SUM(totalTime), 0.0) as total_time
      FROM flights
    ''');

    if (result.isNotEmpty) {
      final row = result.first;
      return {
        'pic': (row['pic'] as num).toDouble(),
        'sic': (row['sic'] as num).toDouble(),
        'dual_received': (row['dual_received'] as num).toDouble(),
        'dual_given': (row['dual_given'] as num).toDouble(),
        'night': (row['night'] as num).toDouble(),
        'actual_inst': (row['actual_inst'] as num).toDouble(),
        'sim_inst': (row['sim_inst'] as num).toDouble(),
        'total_time': (row['total_time'] as num).toDouble(),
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
  // 6. UTILITIES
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
            text: 'Pilot\'s Diarium SQLite Backup',
            subject: 'My Logbook Backup',
          ),
        );

        return result.status == ShareResultStatus.success;
      } else {
        throw Exception("Database file not found at: $path");
      }
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  Future<void> ensureEndorsementsTableExists() async {
    Database db = await instance.database;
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

  Future<void> closeDB() async {
    final db = await instance.database;
    await db.close();
    _database = null;
  }

  // =======================================================
  // 7. FIREBASE CLOUD SYNC ENGINE
  // =======================================================

  Future<void> _syncFlightToCloud(FlightRecord flight, int flightId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return;

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('flights')
          .doc(flightId.toString());

      final data = _flightToMap(flight)..['id'] = flightId;
      await docRef.set(data, SetOptions(merge: true));
      debugPrint("Cloud Sync: Flight $flightId saved.");
    } catch (e) {
      debugPrint("Cloud Sync Error (Save): $e");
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
      debugPrint("Cloud Sync: Flight $flightId deleted.");
    } catch (e) {
      debugPrint("Cloud Sync Error (Delete): $e");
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
      for (var doc in modelSnap.docs) {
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
      for (var doc in aircraftSnap.docs) {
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

      // 3. Restore Flights
      final flightSnap = await userDoc.collection('flights').get();
      for (var doc in flightSnap.docs) {
        final flightData = Map<String, dynamic>.from(doc.data());
        flightData['id'] ??= int.tryParse(doc.id);

        final tailNumber = flightData['aircraftId']?.toString() ?? '';
        final type = flightData['aircraftType']?.toString() ?? '';
        if (tailNumber.isNotEmpty) {
          await _ensureAircraftExists(tailNumber, type);
        }

        await db.insert(
          'flights',
          flightData,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    } catch (e) {
      debugPrint("CRITICAL: Failed to restore from cloud - $e");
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
      final List<Map<String, dynamic>> localModels =
          await db.query('aircraft_models');
      for (var model in localModels) {
        final String docId = model['modelCode'].toString();
        final DocumentReference docRef = firestore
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
      final List<Map<String, dynamic>> localAircraft =
          await db.query('aircraft');
      for (var aircraft in localAircraft) {
        final String docId =
            (aircraft['tailNumber'] ?? aircraft['id']).toString();
        final DocumentReference docRef = firestore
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
      final List<Map<String, dynamic>> localFlights = await db.query('flights');
      for (var flight in localFlights) {
        final String docId = flight['id'].toString();
        final DocumentReference docRef = firestore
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
          "Successfully batch-pushed $count items (models, aircraft & flights) to the cloud!");
    } catch (e) {
      debugPrint("CRITICAL: Failed to push to cloud - $e");
    }
  }

  Future<void> syncModelsToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      debugPrint("Sync Aborted: User is not logged in.");
      return;
    }

    try {
      final db = await database;
      final List<Map<String, dynamic>> localModels =
          await db.query('aircraft_models');

      if (localModels.isEmpty) {
        debugPrint("Sync Skipped: No models to upload.");
        return;
      }

      final firestore = FirebaseFirestore.instance;
      WriteBatch batch = firestore.batch();
      int count = 0;

      for (var model in localModels) {
        final String docId = model['modelCode'].toString();
        final DocumentReference docRef = firestore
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

      debugPrint("Success: $count models synced to the cloud!");
    } catch (e) {
      debugPrint("CRITICAL ERROR: Failed to sync models to cloud - $e");
    }
  }
}
