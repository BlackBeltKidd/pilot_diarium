import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_helper.dart';

enum ExportFormat { csv, tsv }

class ExportHelper {
  static Future<void> exportData(
    BuildContext? context, {
    ExportFormat format = ExportFormat.csv,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final db = await DatabaseHelper.instance.database;
      var flights = await db.query('flights', orderBy: 'date ASC');

      if (startDate != null && endDate != null) {
        final startOfDay =
            DateTime(startDate.year, startDate.month, startDate.day);
        final endOfDay =
            DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999);

        flights = flights.where((flight) {
          final flightDate =
              DateTime.tryParse(flight['date'].toString()) ?? DateTime(1900);
          return !flightDate.isBefore(startOfDay) &&
              !flightDate.isAfter(endOfDay);
        }).toList();
      }

      if (flights.isEmpty) {
        if (context != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("No flights found in that date range!"),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      final String delimiter = format == ExportFormat.csv ? ',' : '\t';
      final String fileExtension = format == ExportFormat.csv ? '.csv' : '.txt';

      final List<String> headers = flights.first.keys.toList();
      final StringBuffer exportBuffer = StringBuffer();

      exportBuffer.writeln(headers.join(delimiter));

      for (final flight in flights) {
        final List<String> rowValues = [];
        for (final header in headers) {
          String value = flight[header]?.toString() ?? '';
          if (value.contains(delimiter) ||
              value.contains('\n') ||
              value.contains('\r') ||
              value.contains('"')) {
            value = '"${value.replaceAll('"', '""')}"';
          }
          rowValues.add(value);
        }
        exportBuffer.writeln(rowValues.join(delimiter));
      }

      if (context == null || !context.mounted) return;

      final String exportContent = exportBuffer.toString();
      final String dateStr = DateTime.now().toString().split(' ')[0];
      final String defaultFileName =
          'pilot_diarium_export_$dateStr$fileExtension';

      showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (BuildContext bottomSheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    "Export Ready",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),

                // --- OPTION 1: SAVE TO DEVICE (File Picker v13) ---
                ListTile(
                  leading: const Icon(Icons.save_alt, color: Colors.green),
                  title: const Text('Save to Phone (Files)'),
                  subtitle: const Text(
                    'Save directly to your Downloads or Documents folder',
                  ),
                  onTap: () async {
                    Navigator.pop(bottomSheetContext);
                    try {
                      final fileBytes = utf8.encode(exportContent);

                      final Uri? outputUri = await FilePicker.saveFile(
                        dialogTitle: 'Save Logbook Export',
                        fileName: defaultFileName,
                        bytes: fileBytes,
                      );

                      if (outputUri != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Saved successfully!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      debugPrint("Save Export Error: $e");
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Failed to save file: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 1),

                // --- OPTION 2: SHARE (Share Plus) ---
                ListTile(
                  leading: const Icon(Icons.share, color: Colors.blueAccent),
                  title: const Text('Share (Email, Drive, etc.)'),
                  subtitle: const Text('Send to another app or contact'),
                  onTap: () async {
                    Navigator.pop(bottomSheetContext);
                    try {
                      final directory = await getTemporaryDirectory();
                      final file = File('${directory.path}/$defaultFileName');
                      await file.writeAsString(exportContent);

                      await SharePlus.instance.share(
                        ShareParams(
                          files: [XFile(file.path)],
                          text: 'Exported logbook data',
                          subject: 'Pilot Logbook Export',
                        ),
                      );
                    } catch (e) {
                      debugPrint("Share Export Error: $e");
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Failed to share file: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      );
    } catch (e) {
      debugPrint("Export Error: $e");
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to export: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- UI COMPATIBILITY METHODS ---
  static Future<void> exportSpreadsheet({
    bool isTsv = false,
    BuildContext? context,
  }) async {
    await exportData(
      context,
      format: isTsv ? ExportFormat.tsv : ExportFormat.csv,
    );
  }
}
