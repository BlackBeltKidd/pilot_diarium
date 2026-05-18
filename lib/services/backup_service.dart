import 'dart:io';
import 'package:file_picker/file_picker.dart'; 
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart'; 
import 'package:flutter/material.dart';
import '../database/database_helper.dart'; 

class BackupService {
  
  /// Allows user to select a .db file and overwrite the current database
  // 1. Notice we changed this to Future<bool>
  static Future<bool> restoreBackup(BuildContext context) async {
    try {
      // 2. Pick the backup file (Using the modern FilePicker.platform syntax)
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.any,
      );

      // 3. THE FIX: If they hit "Cancel", return false immediately!
      if (result == null || result.files.single.path == null) {
        return false; 
      }

      // 4. They picked a file, let's grab it
      File backupFile = File(result.files.single.path!);

      // 5. Get the path to the LIVE database (Fixed to use getDatabasesPath!)
      final dbFolder = await getDatabasesPath();
      final dbPath = join(dbFolder, 'logbook.db'); 

      // 6. Close the database connection before overwriting to avoid file corruption
      await DatabaseHelper.instance.closeDB(); 
      
      // 7. Overwrite the live database
      await backupFile.copy(dbPath);

      // 8. Return true so the Settings Screen knows to show the green SnackBar!
      return true;

    } catch (e) {
      // If it crashes, throw the error back to the Settings Screen so it turns red
      throw Exception(e.toString()); 
    }
  }
}