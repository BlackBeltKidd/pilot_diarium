import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:share_plus/share_plus.dart'; 
import '../models/flight_record.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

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
    // Version 1 triggers _onCreate when you fresh install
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
    await db.insert('aircraft_models', modelData, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getAllModels() async {
    final db = await instance.database;
    return await db.query('aircraft_models', orderBy: 'modelCode ASC');
  }

  Future<void> insertOrUpdateTail(Map<String, dynamic> tailData) async {
    final db = await instance.database;
    await db.insert('aircraft', tailData, conflictAlgorithm: ConflictAlgorithm.replace);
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
  // 4. FLIGHT METHODS (NOW WITH HANGAR CATCHER & CLOUD SYNC!)
  // =======================================================

  /// SILENT HELPER: Ensures the tail number exists before saving the flight
  Future<void> _ensureAircraftExists(String tailNumber, String? modelCode) async {
    if (tailNumber.isEmpty) return;
    
    final db = await instance.database;
    
    // 1. If the model type is new, register a placeholder for it
    String safeModel = (modelCode != null && modelCode.isNotEmpty) ? modelCode : 'UNKNOWN';
    await db.insert(
      'aircraft_models',
      {
        'modelCode': safeModel,
        'aircraftClass': 'Airplane Single Engine Land', // Default placeholder
        'engineType': 'Piston',
      },
      conflictAlgorithm: ConflictAlgorithm.ignore, // Don't overwrite if it already exists!
    );

    // 2. Register the tail number to the Hangar!
    await db.insert(
      'aircraft', 
      {
        'tailNumber': tailNumber.toUpperCase(),
        'modelCode': safeModel,
        'isTAA': 0,
        'isFavorite': 0,
      }, 
      conflictAlgorithm: ConflictAlgorithm.ignore, // Don't overwrite user edits!
    );
  }

  Future<int> insertFlight(FlightRecord flight) async {
    final db = await instance.database;
    
    // Catch and save new tail numbers BEFORE saving the flight
    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    // Save locally
    int newId = await db.insert('flights', _flightToMap(flight));
    
    // Sync to cloud
    _syncFlightToCloud(flight, newId); 
    
    return newId;
  }

  Future<int> updateFlight(FlightRecord flight) async {
    final db = await instance.database;

    // Catch tail numbers here too, just in case they changed it!
    if (flight.aircraftId.isNotEmpty) {
      await _ensureAircraftExists(flight.aircraftId, flight.aircraftType);
    }

    // Update locally
    int rowsAffected = await db.update('flights', _flightToMap(flight), where: 'id = ?', whereArgs: [flight.id]);
    
    // Push update to cloud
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
    
    // Delete locally
    int rowsAffected = await db.delete('flights', where: 'id = ?', whereArgs: [id]); 
    
    // Clean delete from the cloud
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
    
    // IFNULL prevents crashes if the database is completely empty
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
      'pic': 0.0, 'sic': 0.0, 'dual_received': 0.0, 'dual_given': 0.0, 
      'night': 0.0, 'actual_inst': 0.0, 'sim_inst': 0.0, 'total_time': 0.0
    };
  }

  // =======================================================
  // 6. UTILITIES
  // =======================================================

  Future<bool> backupDatabase() async { // Fixed the FFuture typo here!
    try {
      final dbFolder = await getDatabasesPath();
      final path = join(dbFolder, 'logbook.db'); // (Ensure this matches your actual DB name!)
      final file = File(path);
      
      if (await file.exists()) {
        
        // 1. THE FIX: Using the brand new SharePlus.instance syntax
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(path)],
            text: 'Pilot\'s Diarium SQLite Backup',
            subject: 'My Logbook Backup'
          )
        );

        // 2. Check the status!
        if (result.status == ShareResultStatus.success) {
          return true;  // They successfully saved/shared it!
        } else {
          return false; // They dismissed the menu or cancelled.
        }
        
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

  /// Pushes a single flight up to Firebase (if the user is logged in)
  Future<void> _syncFlightToCloud(FlightRecord flight, int flightId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return; // Stop if not logged in

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('flights')
          .doc(flightId.toString()); 

      await docRef.set(_flightToMap(flight), SetOptions(merge: true));
      debugPrint("Cloud Sync: Flight $flightId saved.");
    } catch (e) {
      debugPrint("Cloud Sync Error (Save): $e");
    }
  }

  /// Deletes a single flight from Firebase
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

  /// ---------------------------------------------------------
  /// CLOUD RESTORE ENGINE: Pulls all data from Firebase to local
  /// ---------------------------------------------------------
  Future<void> restoreDataFromCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; // Not logged in, do nothing

    final db = await instance.database;

    try {
      // 1. Ask Firebase for all flights belonging to this user
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('flights')
          .get();

      // 2. Loop through every flight found in the cloud
      for (var doc in snapshot.docs) {
        Map<String, dynamic> flightData = doc.data();

        // 3. Make sure the aircraft is caught by our Hangar Catcher!
        String tailNumber = flightData['aircraftId'] ?? '';
        String type = flightData['aircraftType'] ?? '';
        if (tailNumber.isNotEmpty) {
          await _ensureAircraftExists(tailNumber, type);
        }

        // 4. Insert the flight into the local SQLite database
        // We use 'replace' so if it already exists, it updates it instead of duplicating!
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

  /// ---------------------------------------------------------
  /// CLOUD PUSH ENGINE: Pushes local offline flights AND aircraft to Firebase
  /// ---------------------------------------------------------
  Future<void> pushLocalFlightsToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; // Not logged in

    final db = await instance.database;
    final firestore = FirebaseFirestore.instance;

    try {
      WriteBatch batch = firestore.batch();
      int count = 0;

      // --- 1. PUSH FLIGHTS ---
      final List<Map<String, dynamic>> localFlights = await db.query('flights');
      for (var flight in localFlights) {
        String docId = flight['id'].toString(); 
        DocumentReference docRef = firestore.collection('users').doc(user.uid).collection('flights').doc(docId);
        batch.set(docRef, flight, SetOptions(merge: true)); 
        count++;

        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      // --- 2. PUSH AIRCRAFT (FLEET) ---
      // Make sure 'aircraft' matches your actual SQLite table name!
      final List<Map<String, dynamic>> localAircraft = await db.query('aircraft'); 
      for (var aircraft in localAircraft) {
        // We use the tailNumber as the document ID if possible, otherwise fallback to the SQLite ID
        String docId = aircraft['tailNumber'] ?? aircraft['id'].toString(); 
        DocumentReference docRef = firestore.collection('users').doc(user.uid).collection('aircraft').doc(docId);
        batch.set(docRef, aircraft, SetOptions(merge: true)); 
        count++;

        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }
      
      // Ship any remaining data in the final box!
      if (count % 500 != 0) {
        await batch.commit();
      }
      
      debugPrint("Successfully batch-pushed $count items (flights & aircraft) to the cloud!");
    } catch (e) {
      debugPrint("CRITICAL: Failed to push to cloud - $e");
    }
  }
  // ==========================================
  // CLOUD SYNC: AIRCRAFT MODELS
  // ==========================================
  Future<void> syncModelsToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    
    // 1. Safety Check: Only sync if the user is actually logged in
    if (user == null || user.isAnonymous) {
      debugPrint("Sync Aborted: User is not logged in.");
      return; 
    }

    try {
      // 2. Fetch all local models from SQLite
      final db = await database; // Ensure this matches your local database getter
      final List<Map<String, dynamic>> localModels = await db.query('models');

      if (localModels.isEmpty) {
        debugPrint("Sync Skipped: No models to upload.");
        return;
      }

      final firestore = FirebaseFirestore.instance;
      WriteBatch batch = firestore.batch();
      int count = 0;

      // 3. Loop through local models and stage them for upload
      for (var model in localModels) {
        // We use the local SQLite 'id' as the Firebase Document ID so they perfectly match.
        // If your model table uses a different primary key (like 'modelCode'), change 'id' to that!
        String docId = model['id'].toString(); 

        DocumentReference docRef = firestore
            .collection('users')
            .doc(user.uid)
            .collection('models')
            .doc(docId);

        // SetOptions(merge: true) ensures we update existing records instead of overwriting them completely
        batch.set(docRef, model, SetOptions(merge: true));
        count++;

        // Firebase batches have a strict limit of 500 operations. 
        // If we hit 500, we commit the batch and start a new one.
        if (count % 500 == 0) {
          await batch.commit();
          batch = firestore.batch();
        }
      }

      // 4. Commit any remaining models in the final batch
      if (count % 500 != 0) {
        await batch.commit();
      }

      debugPrint("Success: $count models synced to the cloud!");

    } catch (e) {
      debugPrint("CRITICAL ERROR: Failed to sync models to cloud - $e");
    }
  }
}