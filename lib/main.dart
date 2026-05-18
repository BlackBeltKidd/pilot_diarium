import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'helper/import_helper.dart'; 
import 'database/database_helper.dart';
import 'package:firebase_core/firebase_core.dart'; 
import 'firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const PilotLogbookApp()); 
}

class PilotLogbookApp extends StatelessWidget {
  const PilotLogbookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pilot Logbook',
      debugShowCheckedModeBanner: false,
      
      scrollBehavior: NoStretchScrollBehavior(), 
      
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        useMaterial3: true,
        
        // --- ADD THESE LINES TO KILL INTERACTION SOUNDS GLOBALLY ---
        listTileTheme: const ListTileThemeData(enableFeedback: false),
        elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(enableFeedback: false)),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(enableFeedback: false)),
        iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(enableFeedback: false)),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(enableFeedback: false)),
        // -----------------------------------------------------------
      ),
      home: const SplashScreen(), 
    );
  }
}

class DataImportScreen extends StatefulWidget {
  const DataImportScreen({super.key});

  @override
  State<DataImportScreen> createState() => _DataImportScreenState();
}

class _DataImportScreenState extends State<DataImportScreen> {
  bool _isLoading = false;
  String _statusMessage = "Select a CSV or TSV file to import your previous flights.";

  Future<void> _pickAndImportFile() async {
    setState(() { _isLoading = true; _statusMessage = "Selecting file..."; });

    try {
      FilePickerResult? result = await FilePicker.pickFiles(type: FileType.any);

      if (result != null && result.files.single.path != null) {
        File file = File(result.files.single.path!);
        setState(() => _statusMessage = "Reading file: ${result.files.single.name}...");
        
        final String rawText = await file.readAsString();
        
        setState(() => _statusMessage = "Analyzing file structure & importing data...");
        
        // --- THE NEW SUPER PARSER ---
        // Hands the entire file to the helper, which returns a map of how many items it saved
        Map<String, int> results = await ImportHelper.processSmartImport(rawText);
        
        int aircraftSaved = results['aircraft'] ?? 0;
        int flightsSaved = results['flights'] ?? 0;

        setState(() => _statusMessage = "✅ Success!\nAdded $aircraftSaved Aircraft\nAdded $flightsSaved Flights");
        
      } else {
        setState(() => _statusMessage = "Import cancelled.");
      }
    } catch (e) {
      setState(() => _statusMessage = "❌ Error during import: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _clearDatabase() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Clear All Data?"),
        content: const Text("This will permanently delete all flights, specific aircraft, AND aircraft models in your local logbook and cloud backup. This cannot be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(
            onPressed: () async {
              Navigator.pop(context); 
              setState(() => _isLoading = true);
              
              try {
                // 1. WIPE LOCAL SQLITE DATABASE
                final db = await DatabaseHelper.instance.database;
                await db.delete('flights');
                await db.delete('aircraft'); 
                await db.delete('models'); 

                // 2. WIPE FIREBASE CLOUD DATA (If logged in)
                final user = FirebaseAuth.instance.currentUser;
                if (user != null && !user.isAnonymous) {
                  final firestore = FirebaseFirestore.instance;
                  
                  WriteBatch batch = firestore.batch();
                  int count = 0;

                  // --- A. DELETE ALL CLOUD FLIGHTS ---
                  final flightDocs = await firestore
                      .collection('users')
                      .doc(user.uid)
                      .collection('flights')
                      .get();

                  for (var doc in flightDocs.docs) {
                    batch.delete(doc.reference); 
                    count++;
                    if (count % 500 == 0) {
                      await batch.commit();
                      batch = firestore.batch();
                    }
                  }

                  // --- B. DELETE ALL CLOUD AIRCRAFT ---
                  final aircraftDocs = await firestore
                      .collection('users')
                      .doc(user.uid)
                      .collection('aircraft') 
                      .get();

                  for (var doc in aircraftDocs.docs) {
                    batch.delete(doc.reference); 
                    count++;
                    if (count % 500 == 0) {
                      await batch.commit();
                      batch = firestore.batch();
                    }
                  }

                  // --- C. DELETE ALL CLOUD MODELS  ---
                  final modelDocs = await firestore
                      .collection('users')
                      .doc(user.uid)
                      .collection('models')
                      .get();

                  for (var doc in modelDocs.docs) {
                    batch.delete(doc.reference); 
                    count++;
                    if (count % 500 == 0) {
                      await batch.commit();
                      batch = firestore.batch();
                    }
                  }
                  
                  // Fire any remaining deletions in the final batch
                  if (count % 500 != 0) {
                    await batch.commit();
                  }
                }

                setState(() {
                  _statusMessage = "Logbook and Hangar completely wiped locally and in the cloud. Ready for fresh import.";
                });
              } catch (e) {
                setState(() {
                  _statusMessage = "Error clearing database: $e";
                });
              } finally {
                setState(() => _isLoading = false);
              }
            }, 
            child: const Text("Delete All", style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data Management')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.cloud_sync_outlined, size: 80, color: Colors.blueAccent.withValues(alpha: 0.8)),
              const SizedBox(height: 24),
              Text(_statusMessage, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.grey)),
              const SizedBox(height: 40),
            
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else ...[
              // THE FIX: The Backup Button!
              ElevatedButton.icon(
                onPressed: () async {
                  await DatabaseHelper.instance.backupDatabase();
                },
                icon: const Icon(Icons.save_alt),
                label: const Text("Backup Logbook (.db)", style: TextStyle(fontSize: 18)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 16),
              
              // Import Button
              ElevatedButton.icon(
                onPressed: _pickAndImportFile,
                icon: const Icon(Icons.upload_file),
                label: const Text("Import CSV/TSV", style: TextStyle(fontSize: 18)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 24),
              
              // Wipe Button
              OutlinedButton.icon(
                onPressed: _clearDatabase,
                icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                label: const Text("Wipe Database (Reset)", style: TextStyle(color: Colors.redAccent)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.redAccent),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ]
          ],
        ),
      ),
    ),
  );
}
} // --- THE ULTIMATE STRETCH KILLER ---
class NoStretchScrollBehavior extends MaterialScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
      BuildContext context, Widget child, ScrollableDetails details) {
    return child; 
  }
}