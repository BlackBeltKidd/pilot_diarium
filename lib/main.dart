import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'core/flight_time.dart';
import 'database/database_helper.dart';
import 'helper/import_helper.dart';
import 'screens/splash_screen.dart';

typedef BatchRow = Map<String, dynamic>;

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
  bool _skipDuplicates = true;
  ImportPreview? _pendingPreview;
  List<BatchRow> _recentBatches = [];
  String _statusMessage =
      'Select a MyFlightbook, ForeFlight, or LogTen Pro CSV/TSV file to preview before importing.';

  @override
  void initState() {
    super.initState();
    _loadImportBatches();
  }

  Future<void> _loadImportBatches() async {
    final batches = await DatabaseHelper.instance.getImportBatches();
    if (!mounted) return;
    setState(() => _recentBatches = batches);
  }

  Future<void> _pickAndPreviewFile() async {
    setState(() {
      _isLoading = true;
      _pendingPreview = null;
      _statusMessage = 'Selecting file...';
    });

    try {
      final PlatformFile? pickedFile = await FilePicker.pickFile(
        type: FileType.any,
      );

      if (pickedFile != null && pickedFile.path != null) {
        final File file = File(pickedFile.path!);
        if (!mounted) return;
        setState(() => _statusMessage = 'Reading ${pickedFile.name}...');

        final String rawText = await file.readAsString();
        if (!mounted) return;
        setState(
          () => _statusMessage = 'Reconciling totals & checking duplicates...',
        );

        final preview = await ImportHelper.analyzeImport(
          rawText,
          fileName: pickedFile.name,
        );

        if (!mounted) return;
        setState(() {
          _pendingPreview = preview;
          _statusMessage =
              'Detected ${preview.sourceFormat.label} export. Verify totals below before committing.';
        });
      } else {
        if (!mounted) return;
        setState(() => _statusMessage = 'Import cancelled.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Error reading file: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _commitPendingImport() async {
    final preview = _pendingPreview;
    if (preview == null) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Committing flights to SQLite & audit chain...';
    });

    try {
      final result = await ImportHelper.commitImport(
        preview,
        skipDuplicates: _skipDuplicates,
      );

      await _loadImportBatches();
      if (!mounted) return;
      setState(() {
        _pendingPreview = null;
        _statusMessage =
            'Imported ${result.flightsSaved} flights & ${result.aircraftSaved} aircraft '
            'from ${result.sourceFormat.label}'
            '${result.duplicatesSkipped > 0 ? ' (${result.duplicatesSkipped} duplicates skipped)' : ''}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Error during import: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _rollbackBatch(BatchRow batch) async {
    final batchId = batch['id']?.toString() ?? '';
    if (batchId.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo Import Batch?'),
        content: Text(
          'This will remove all ${batch['rowCount']} flights imported from '
          '${batch['sourceFilename'] ?? batch['sourceSystem']} locally and in the cloud.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Undo Import',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    setState(() => _isLoading = true);

    try {
      final deleted =
          await DatabaseHelper.instance.rollbackImportBatch(batchId);
      await _loadImportBatches();
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Rolled back $deleted flights from batch $batchId.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Rollback failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _clearDatabase() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text(
          'This will permanently delete all flights, specific aircraft, AND aircraft models in your local logbook and cloud backup. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _isLoading = true);

              try {
                final db = await DatabaseHelper.instance.database;
                await db.delete('flights');
                await db.delete('aircraft');
                await db.delete('aircraft_models');
                await db.delete('import_batches');
                await db.delete('approaches');
                await db.delete('weather_snapshots');
                await db.delete('audit_chain');

                final user = FirebaseAuth.instance.currentUser;
                if (user != null && !user.isAnonymous) {
                  final firestore = FirebaseFirestore.instance;
                  WriteBatch batch = firestore.batch();
                  int count = 0;

                  for (final col in ['flights', 'aircraft', 'models']) {
                    final docs = await firestore
                        .collection('users')
                        .doc(user.uid)
                        .collection(col)
                        .get();
                    for (final doc in docs.docs) {
                      batch.delete(doc.reference);
                      count++;
                      if (count % 500 == 0) {
                        await batch.commit();
                        batch = firestore.batch();
                      }
                    }
                  }

                  if (count % 500 != 0) {
                    await batch.commit();
                  }
                }

                await _loadImportBatches();
                if (!mounted) return;
                setState(() {
                  _pendingPreview = null;
                  _statusMessage =
                      'Logbook and Hangar completely wiped locally and in the cloud. Ready for fresh import.';
                });
              } catch (e) {
                if (!mounted) return;
                setState(() {
                  _statusMessage = 'Error clearing database: $e';
                });
              } finally {
                if (mounted) {
                  setState(() => _isLoading = false);
                }
              }
            },
            child: const Text(
              'Delete All',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReconciliationCard(ImportPreview preview) {
    final totalDec = FlightTime.formatTotalDecimal([preview.totalTimeMin]);
    final totalHm = FlightTime.formatHHMM(preview.totalTimeMin);
    final picDec = FlightTime.formatTotalDecimal([preview.picMin]);
    final nightDec = FlightTime.formatTotalDecimal([preview.nightMin]);
    final xcDec = FlightTime.formatTotalDecimal([preview.xcMin]);
    final instDec = FlightTime.formatTotalDecimal([preview.instMin]);

    final flightsToCommit =
        _skipDuplicates ? preview.newFlightCount : preview.flights.length;

    return Card(
      color: Colors.blueGrey.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.blueAccent.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Preview: ${preview.sourceFormat.label}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
                Text(
                  '${preview.flights.length} rows',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
            const Divider(height: 20),
            _previewRow('Total Time', '$totalDec hrs ($totalHm)'),
            _previewRow('PIC', '$picDec hrs'),
            _previewRow('Cross-Country', '$xcDec hrs'),
            _previewRow('Night', '$nightDec hrs'),
            _previewRow('Instrument (Act+Sim)', '$instDec hrs'),
            _previewRow('Aircraft Profiles', '${preview.aircraft.length}'),
            if (preview.duplicateCount > 0)
              _previewRow(
                'Potential Duplicates',
                '${preview.duplicateCount}',
                valueColor: Colors.orangeAccent,
              ),
            if (preview.warningFlightCount > 0)
              _previewRow(
                'Audit Flags (Needs Review)',
                '${preview.warningFlightCount} flights',
                valueColor: Colors.amberAccent,
              ),
            if (preview.duplicateCount > 0) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Skip duplicate flights'),
                subtitle: const Text('Matches date, tail, route & duration'),
                value: _skipDuplicates,
                onChanged: (val) => setState(() => _skipDuplicates = val),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _pendingPreview = null;
                      _statusMessage = 'Import preview dismissed.';
                    }),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: flightsToCommit == 0 && preview.aircraft.isEmpty
                        ? null
                        : _commitPendingImport,
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text('Import $flightsToCommit Flights'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: valueColor ?? Colors.white,
            ),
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
                size: 72,
                color: Colors.blueAccent.withValues(alpha: 0.8),
              ),
              const SizedBox(height: 16),
              Text(
                _statusMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else ...[
                if (_pendingPreview != null) ...[
                  _buildReconciliationCard(_pendingPreview!),
                  const SizedBox(height: 24),
                ],
                ElevatedButton.icon(
                  onPressed: _pickAndPreviewFile,
                  icon: const Icon(Icons.upload_file),
                  label: const Text(
                    'Import CSV / TSV (Preview First)',
                    style: TextStyle(fontSize: 17),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    try {
                      final success =
                          await DatabaseHelper.instance.backupDatabase();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? 'Backup saved successfully!'
                                : 'Backup cancelled.',
                          ),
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
                  label: const Text(
                    'Backup Logbook (.db)',
                    style: TextStyle(fontSize: 17),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                if (_recentBatches.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  const Text(
                    'Recent Imports (One-Click Undo)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._recentBatches.take(5).map((batch) {
                    final hrs = FlightTime.formatTotalDecimal([
                      int.tryParse(
                              batch['importedTotalMin']?.toString() ?? '0') ??
                          0,
                    ]);
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        title: Text(
                          '${batch['sourceSystem']} • ${batch['rowCount']} flights',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${batch['sourceFilename'] ?? batch['id']} ($hrs hrs)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: TextButton.icon(
                          onPressed: () => _rollbackBatch(batch),
                          icon: const Icon(
                            Icons.undo,
                            color: Colors.orangeAccent,
                            size: 18,
                          ),
                          label: const Text(
                            'Undo',
                            style: TextStyle(color: Colors.orangeAccent),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: _clearDatabase,
                  icon: const Icon(
                    Icons.delete_forever,
                    color: Colors.redAccent,
                  ),
                  label: const Text(
                    'Wipe Database (Reset)',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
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
