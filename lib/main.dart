import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'database/database_helper.dart';
import 'helper/import_helper.dart';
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
      title: "Pilot's Diarium",
      debugShowCheckedModeBanner: false,
      scrollBehavior: NoStretchScrollBehavior(),
      builder: (BuildContext context, Widget? child) {
        // ignore: deprecated_member_use
        return MaterialUiCompatibilityBridge(child: child!);
      },
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        useMaterial3: true,
        listTileTheme: const ListTileThemeData(enableFeedback: false),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(enableFeedback: false),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(enableFeedback: false),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(enableFeedback: false),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(enableFeedback: false),
        ),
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
  String _statusMessage =
      "Select a CSV or TSV file to import your previous flights.";

  Future<void> _pickAndImportFile() async {
    setState(() {
      _isLoading = true;
      _statusMessage = "Selecting file...";
    });

    try {
      final PlatformFile? pickedFile = await FilePicker.pickFile(
        type: FileType.any,
      );

      if (pickedFile != null && pickedFile.path != null) {
        final File file = File(pickedFile.path!);
        if (!mounted) return;
        setState(() => _statusMessage = "Reading file: ${pickedFile.name}...");

        final String rawText = await file.readAsString();
        if (!mounted) return;
        setState(() =>
            _statusMessage = "Analyzing file structure & importing data...");

        Map<String, int> results =
            await ImportHelper.processSmartImport(rawText);

        int aircraftSaved = results['aircraft'] ?? 0;
        int flightsSaved = results['flights'] ?? 0;

        if (aircraftSaved > 0 || flightsSaved > 0) {
          await DatabaseHelper.instance.pushLocalFlightsToCloud();
        }

        if (!mounted) return;
        setState(() => _statusMessage =
            "✅ Success!\nAdded $aircraftSaved Aircraft\nAdded $flightsSaved Flights");
      } else {
        if (!mounted) return;
        setState(() => _statusMessage = "Import cancelled.");
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = "❌ Error during import: $e");
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _clearDatabase() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Clear All Data?"),
        content: const Text(
          "This will permanently delete all flights, specific aircraft, AND aircraft models in your local logbook and cloud backup. This cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _isLoading = true);

              try {
                // 1. WIPE LOCAL SQLITE DATABASE
                final db = await DatabaseHelper.instance.database;
                await db.delete('flights');
                await db.delete('aircraft');
                await db.delete('aircraft_models');

                // 2. WIPE FIREBASE CLOUD DATA (If logged in)
                final user = FirebaseAuth.instance.currentUser;
                if (user != null && !user.isAnonymous) {
                  final firestore = FirebaseFirestore.instance;

                  WriteBatch batch = firestore.batch();
                  int count = 0;

                  // A. DELETE ALL CLOUD FLIGHTS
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

                  // B. DELETE ALL CLOUD AIRCRAFT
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

                  // C. DELETE ALL CLOUD MODELS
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

                  if (count % 500 != 0) {
                    await batch.commit();
                  }
                }

                if (!mounted) return;
                setState(() {
                  _statusMessage =
                      "Logbook and Hangar completely wiped locally and in the cloud. Ready for fresh import.";
                });
              } catch (e) {
                if (!mounted) return;
                setState(() {
                  _statusMessage = "Error clearing database: $e";
                });
              } finally {
                if (mounted) {
                  setState(() => _isLoading = false);
                }
              }
            },
            child: const Text("Delete All",
                style: TextStyle(color: Colors.redAccent)),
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
              Icon(
                Icons.cloud_sync_outlined,
                size: 80,
                color: Colors.blueAccent.withValues(alpha: 0.8),
              ),
              const SizedBox(height: 24),
              Text(
                _statusMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 40),
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else ...[
                ElevatedButton.icon(
                  onPressed: () async {
                    try {
                      final success =
                          await DatabaseHelper.instance.backupDatabase();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(success
                              ? 'Backup saved successfully!'
                              : 'Backup cancelled.'),
                          backgroundColor: success ? Colors.green : Colors.grey,
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Backup failed: $e'),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.save_alt),
                  label: const Text("Backup Logbook (.db)",
                      style: TextStyle(fontSize: 18)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _pickAndImportFile,
                  icon: const Icon(Icons.upload_file),
                  label: const Text("Import CSV/TSV",
                      style: TextStyle(fontSize: 18)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _clearDatabase,
                  icon:
                      const Icon(Icons.delete_forever, color: Colors.redAccent),
                  label: const Text("Wipe Database (Reset)",
                      style: TextStyle(color: Colors.redAccent)),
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
}

class NoStretchScrollBehavior extends MaterialScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
