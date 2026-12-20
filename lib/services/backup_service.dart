import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../database/database_helper.dart';

class BackupService {
  /// Allows the user to select a valid SQLite (.db) backup and restore it.
  static Future<bool> restoreBackup([BuildContext? context]) async {
    try {
      final PlatformFile? pickedFile = await FilePicker.pickFile(
        type: FileType.any,
      );

      if (pickedFile == null || pickedFile.path == null) {
        return false;
      }

      final File backupFile = File(pickedFile.path!);
      if (!await backupFile.exists()) {
        throw Exception('Backup file could not be accessed.');
      }

      // Verify SQLite 3 magic header before closing or overwriting the live DB
      final List<int> headerBytes =
          await backupFile.openRead(0, 16).expand((chunk) => chunk).toList();
      if (headerBytes.length < 16 ||
          utf8.decode(headerBytes.sublist(0, 16), allowMalformed: true) !=
              'SQLite format 3\x00') {
        throw Exception(
          'Selected file is not a valid SQLite (.db) logbook backup.',
        );
      }

      final String dbFolder = await getDatabasesPath();
      final String dbPath = join(dbFolder, 'logbook.db');

      // Close active DB connection and remove any stale WAL/SHM journal files
      await DatabaseHelper.instance.closeDB();

      for (final suffix in ['-wal', '-shm']) {
        final journalFile = File('$dbPath$suffix');
        if (await journalFile.exists()) {
          await journalFile.delete();
        }
      }

      // Overwrite live database and ensure newer tables exist on older backups
      await backupFile.copy(dbPath);
      await DatabaseHelper.instance.database;
      await DatabaseHelper.instance.ensureEndorsementsTableExists();

      return true;
    } catch (e) {
      final cleanMessage = e.toString().replaceFirst('Exception: ', '');
      throw Exception(cleanMessage);
    }
  }
}
