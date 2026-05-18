import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import '../database/database_helper.dart';

enum ExportFormat { csv, tsv }

class ExportHelper {
  
  // 1. ADDED START AND END DATE PARAMETERS
  static Future<void> exportData(BuildContext? context, {
    ExportFormat format = ExportFormat.csv,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final db = await DatabaseHelper.instance.database;
      List<Map<String, dynamic>> flights = await db.query('flights');

      // 2. THE DATE FILTER LOGIC
      if (startDate != null && endDate != null) {
        flights = flights.where((flight) {
          DateTime flightDate = DateTime.tryParse(flight['date'].toString()) ?? DateTime(1900);
          
          // Push the end date to the very last second of the day so it includes flights ON that day
          DateTime endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
          
          return flightDate.isAfter(startDate.subtract(const Duration(days: 1))) && 
                 flightDate.isBefore(endOfDay);
        }).toList();
      }

      if (flights.isEmpty) {
        if (context != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("No flights found in that date range!"), backgroundColor: Colors.orange),
          );
        }
        return;
      }

      String delimiter = format == ExportFormat.csv ? ',' : '\t';
      String fileExtension = format == ExportFormat.csv ? '.csv' : '.txt';

      List<String> headers = flights.first.keys.toList();
      StringBuffer exportData = StringBuffer();
      
      exportData.writeln(headers.join(delimiter));

      for (var flight in flights) {
        List<String> rowValues = [];
        for (String header in headers) {
          String value = flight[header]?.toString() ?? '';
          if (value.contains(delimiter) || value.contains('\n') || value.contains('"')) {
            value = '"${value.replaceAll('"', '""')}"';
          }
          rowValues.add(value);
        }
        exportData.writeln(rowValues.join(delimiter));
      }

      // --- NEW: WE INTERCEPT THE FILE CREATION HERE ---
      
      if (context == null || !context.mounted) return;
      
      String dateStr = DateTime.now().toString().split(' ')[0]; 
      String defaultFileName = 'pilot_diarium_export_$dateStr$fileExtension';

      // Show the beautiful native Bottom Sheet!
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
                  child: Text("Export Ready", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                
                // --- OPTION 1: SAVE TO PHONE (File Picker) ---
                ListTile(
                  leading: const Icon(Icons.save_alt, color: Colors.green),
                  title: const Text('Save to Phone (Files)'),
                  subtitle: const Text('Save directly to your Downloads or Documents folder'),
                  onTap: () async {
                    Navigator.pop(bottomSheetContext); // Close the menu
                    
                    String? outputFile = await FilePicker.saveFile(
                      dialogTitle: 'Save Logbook Export',
                      fileName: defaultFileName,
                      type: FileType.custom,
                      allowedExtensions: [format == ExportFormat.csv ? 'csv' : 'txt'],
                    );

                    if (outputFile != null) {
                      File file = File(outputFile);
                      await file.writeAsString(exportData.toString());
                      
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Saved successfully!'), backgroundColor: Colors.green)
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
                    Navigator.pop(bottomSheetContext); // Close the menu
                    
                    // For sharing, we save it to the hidden cache folder
                    final directory = await getTemporaryDirectory();
                    final file = File('${directory.path}/$defaultFileName');
                    await file.writeAsString(exportData.toString());

                    // Then hand it to the native Share Sheet
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [XFile(file.path)], 
                        text: 'Exported logbook data', 
                        subject: 'Pilot Logbook Export',
                      )
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        }
      );

    } catch (e) {
      debugPrint("Export Error: $e");
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to export: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  // --- UI COMPATIBILITY METHODS ---
  static Future<void> exportSpreadsheet({bool isTsv = false, BuildContext? context}) async {
    await exportData(context, format: isTsv ? ExportFormat.tsv : ExportFormat.csv);
  }
}