import 'package:material_ui/material_ui.dart';
import 'package:pilot_diarium/screens/endorsements_wallet_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/backup_service.dart';
import '../helper/export_helper.dart';
import '../database/database_helper.dart';
import '../managers/visibility_manager.dart';
import 'faa_8710_screen.dart';
import 'package:flutter/services.dart';
import 'auth_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

// --- THE SMART EXPORT DIALOG (Now with Quick Select!) ---
Future<void> _showExportDialog(BuildContext context) async {
  ExportFormat selectedFormat = ExportFormat.csv;
  String selectedPreset = 'All Time'; // Quick-select default
  DateTimeRange? customDateRange;

  await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Export Logbook Data'),
            // Wrapped in a ScrollView so it doesn't break on small screens
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("1. Select Format:",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<ExportFormat>(
                    initialValue: selectedFormat,
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                    items: const [
                      DropdownMenuItem(
                          value: ExportFormat.csv,
                          child: Text('Standard (.csv)')),
                      DropdownMenuItem(
                          value: ExportFormat.tsv,
                          child: Text('Alternative (.txt)')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedFormat = val);
                      }
                    },
                  ),

                  const SizedBox(height: 20),

                  const Text("2. Select Date Range:",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),

                  // --- THE NEW QUICK-SELECT DROPDOWN ---
                  DropdownButtonFormField<String>(
                    initialValue: selectedPreset,
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                    items: [
                      'All Time',
                      'Last 7 Days',
                      'This Month',
                      'Last Month',
                      'This Quarter',
                      'This Year',
                      'Last Year',
                      'Custom Range...'
                    ]
                        .map((preset) => DropdownMenuItem(
                            value: preset, child: Text(preset)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedPreset = val);
                      }
                    },
                  ),

                  // --- ONLY SHOW THE CALENDAR IF THEY PICK "CUSTOM" ---
                  if (selectedPreset == 'Custom Range...') ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.date_range),
                        label: Text(
                          customDateRange == null
                              ? 'Tap to pick dates'
                              : '${DateFormat('MMM dd, yyyy').format(customDateRange!.start)} - ${DateFormat('MMM dd, yyyy').format(customDateRange!.end)}',
                          style: TextStyle(
                              fontSize: customDateRange == null ? 14 : 12),
                        ),
                        onPressed: () async {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(1900),
                            lastDate: DateTime.now(),
                            initialDateRange: customDateRange,
                            builder: (context, child) {
                              return Theme(
                                data: ThemeData.light().copyWith(
                                  colorScheme: const ColorScheme.light(
                                    primary: Colors.blueAccent,
                                    onPrimary: Colors.white,
                                    surface: Colors.white,
                                    onSurface: Colors.black,
                                  ),
                                  dialogTheme: const DialogThemeData(
                                    backgroundColor: Colors.white,
                                  ),
                                ),
                                child: child!,
                              );
                            },
                          );
                          if (picked != null) {
                            setDialogState(() => customDateRange = picked);
                          }
                        },
                      ),
                    ),
                  ]
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(context);

                  // --- THE DATE CALCULATOR ENGINE ---
                  DateTime now = DateTime.now();
                  DateTime? finalStart;
                  DateTime? finalEnd;

                  switch (selectedPreset) {
                    case 'Last 7 Days':
                      finalStart = now.subtract(const Duration(days: 7));
                      finalEnd = now;
                      break;
                    case 'This Month':
                      finalStart = DateTime(now.year, now.month, 1);
                      finalEnd = now;
                      break;
                    case 'Last Month':
                      finalStart = DateTime(now.year, now.month - 1, 1);
                      // Day 0 of the current month is the last day of the previous month!
                      finalEnd = DateTime(now.year, now.month, 0);
                      break;
                    case 'This Quarter':
                      int currentQuarter = ((now.month - 1) / 3).floor() + 1;
                      int startMonth = (currentQuarter - 1) * 3 + 1;
                      finalStart = DateTime(now.year, startMonth, 1);
                      finalEnd = now;
                      break;
                    case 'This Year':
                      finalStart = DateTime(now.year, 1, 1);
                      finalEnd = now;
                      break;
                    case 'Last Year':
                      finalStart = DateTime(now.year - 1, 1, 1);
                      finalEnd = DateTime(now.year - 1, 12, 31);
                      break;
                    case 'Custom Range...':
                      finalStart = customDateRange?.start;
                      finalEnd = customDateRange?.end;
                      break;
                    case 'All Time':
                    default:
                      finalStart = null;
                      finalEnd = null;
                  }

                  // 🚀 Launch the export with the calculated dates!
                  ExportHelper.exportData(context,
                      format: selectedFormat,
                      startDate: finalStart,
                      endDate: finalEnd);
                },
                child: const Text('Export'),
              ),
            ],
          );
        });
      });
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _rapidApiKeyController = TextEditingController();
  final TextEditingController _logbookNameController = TextEditingController();

  bool _isStudent = false;
  bool _isInstructor = false;
  bool _isCommercial = false;
  bool _autoWeatherEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    bool weatherSetting = await VisibilityManager.getAutoWeatherEnabled();
    setState(() {
      _autoWeatherEnabled = weatherSetting;
      _apiKeyController.text = prefs.getString('api_ninjas_key') ?? '';
      _rapidApiKeyController.text = prefs.getString('rapid_api_key') ?? '';
      _logbookNameController.text =
          prefs.getString('logbook_name') ?? "Pilot's Diarium";
      _isStudent = prefs.getBool('is_student') ?? false;
      _isInstructor = prefs.getBool('is_instructor') ?? false;
      _isCommercial = prefs.getBool('is_commercial') ?? false;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_ninjas_key', _apiKeyController.text.trim());
    await prefs.setString('rapid_api_key', _rapidApiKeyController.text.trim());
    await prefs.setString('logbook_name', _logbookNameController.text.trim());
    await prefs.setBool('is_student', _isStudent);
    await prefs.setBool('is_instructor', _isInstructor);
    await prefs.setBool('is_commercial', _isCommercial);
  }

  // --- UPDATED: SMART DEFAULTS LOGIC ---
  Future<void> _applySmartDefaults(String profile, bool isEnabled) async {
    if (profile == 'Student') {
      await VisibilityManager.setFieldVisibility('dualReceived', isEnabled);
      await VisibilityManager.setFieldVisibility(
          'instructorDetails', isEnabled);
    } else if (profile == 'Instructor') {
      await VisibilityManager.setFieldVisibility('dualGiven', isEnabled);
    } else if (profile == 'Commercial') {
      await VisibilityManager.setFieldVisibility('sic', isEnabled);
      await VisibilityManager.setFieldVisibility('flightRule', isEnabled);
      await VisibilityManager.setFieldVisibility('totalDuty', isEnabled);
      await VisibilityManager.setFieldVisibility('blockTimes', isEnabled);
    }
  }

  Future<void> _launchNinjaURL() async {
    final Uri url = Uri.parse('https://api-ninjas.com/profile');
    if (!await launchUrl(url)) debugPrint('Could not launch $url');
  }

  Future<void> _launchRapidURL() async {
    final Uri url =
        Uri.parse('https://rapidapi.com/aedbx-aedbx/api/aerodatabox/pricing');
    if (!await launchUrl(url)) debugPrint('Could not launch $url');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // ==========================================
          // LOGBOOK CUSTOMIZATION
          // ==========================================
          const Text("Logbook Customization",
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent)),
          const SizedBox(height: 12),
          TextFormField(
            controller: _logbookNameController,
            decoration: const InputDecoration(
                labelText: 'Logbook Name', border: OutlineInputBorder()),
            onChanged: (val) => _saveSettings(),
          ),
          const SizedBox(height: 24),

          const Text("Pilot Profile",
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent)),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text("Commercial"),
            subtitle:
                const Text("Auto-enables SIC, Duty, Block Times, & Rules"),
            value: _isCommercial,
            onChanged: (val) {
              setState(() => _isCommercial = val);
              _applySmartDefaults('Commercial', val);
              _saveSettings();
            },
          ),
          SwitchListTile(
            title: const Text("Student"),
            subtitle:
                const Text("Auto-enables 'Dual Received' & Signature fields"),
            value: _isStudent,
            onChanged: (val) {
              setState(() => _isStudent = val);
              _applySmartDefaults('Student', val);
              _saveSettings();
            },
          ),
          SwitchListTile(
            title: const Text("Flight Instructor"),
            subtitle: const Text("Auto-enables 'Dual Given' field"),
            value: _isInstructor,
            onChanged: (val) {
              setState(() => _isInstructor = val);
              _applySmartDefaults('Instructor', val);
              _saveSettings();
            },
          ),

          const Divider(height: 32),
          const Text("Data Management",
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent)),
          const SizedBox(height: 8),

          ListTile(
            leading: const Icon(Icons.import_export, color: Colors.green),
            title: const Text('Export Logbook Data'),
            subtitle: const Text(
                'Choose format (.csv / .txt) and filter by date range'),
            onTap: () =>
                _showExportDialog(context), // <--- Triggers the new popup!
          ),
          const Divider(),

          ListTile(
            leading: const Icon(Icons.account_balance_wallet,
                color: Colors.greenAccent),
            title: const Text('Digital Endorsements Wallet'),
            subtitle:
                const Text('Securely store CFI signatures and certificates'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const EndorsementsWalletScreen()),
              );
            },
          ),
          const Divider(),

          ListTile(
            leading: const Icon(Icons.assignment, color: Colors.orange),
            title: const Text('FAA 8710-1 Summary'),
            subtitle: const Text(
                'Auto-calculates hours for your IACRA / checkride application'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const Faa8710Screen()),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_upload, color: Colors.blueAccent),
            title: const Text("Backup Logbook"),
            subtitle:
                const Text("Save a copy to Phone, Google Drive, or iCloud"),
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Preparing backup...'),
                    duration: Duration(seconds: 1)),
              );

              try {
                // 1. Wait for the boolean result from our helper
                bool wasSuccessful =
                    await DatabaseHelper.instance.backupDatabase();

                if (context.mounted) {
                  if (wasSuccessful) {
                    // 2. ONLY show this if they actually saved it!
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Backup saved successfully!'),
                          backgroundColor: Colors.green),
                    );
                  } else {
                    // 3. Optional: Let them know it was cancelled, or just leave it blank!
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Backup cancelled.'),
                          backgroundColor: Colors.grey),
                    );
                  }
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Backup Failed: $e'),
                        backgroundColor: Colors.redAccent),
                  );
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore,
                color: Colors.orangeAccent),
            title: const Text("Restore Logbook"),
            subtitle: const Text("Overwrite current data with a backup file"),
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Opening files...'),
                    duration: Duration(seconds: 1)),
              );

              try {
                // 1. Wait for the boolean result from our helper
                bool wasSuccessful = await BackupService.restoreBackup(context);

                if (context.mounted) {
                  if (wasSuccessful) {
                    // 2. ONLY show this if they actually picked a file and it copied!
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Logbook restored successfully!'),
                          backgroundColor: Colors.green),
                    );
                  } else {
                    // 3. Show grey if they hit cancel
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Restore cancelled.'),
                          backgroundColor: Colors.grey),
                    );
                  }
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Restore Failed: $e'),
                        backgroundColor: Colors.redAccent),
                  );
                }
              }
            },
          ),

          const Divider(height: 32),

          const Padding(
            padding: EdgeInsets.only(top: 24.0, bottom: 8.0, left: 4.0),
            child: Text("Automation",
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent)),
          ),
          Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: SwitchListTile(
              title: const Text('Auto-Fetch Weather'),
              subtitle: const Text(
                  'Automatically download historical METARs when saving a flight.'),
              secondary:
                  const Icon(Icons.cloud_download, color: Colors.blueAccent),
              value: _autoWeatherEnabled,
              onChanged: (bool value) async {
                setState(() => _autoWeatherEnabled = value);
                await VisibilityManager.setAutoWeatherEnabled(value);
              },
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),

          const Padding(
            padding: EdgeInsets.only(top: 24.0, bottom: 8.0, left: 4.0),
            child: Text("External API Configuration",
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent)),
          ),

          Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text("Airport Data Integration",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiKeyController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'API Ninjas Key',
                      prefixIcon: Icon(Icons.location_on),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _launchNinjaURL,
                      child: const Text("Get free key here.",
                          style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text("Aircraft Registry Integration",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _rapidApiKeyController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'AeroDataBox Key (RapidAPI)',
                      prefixIcon: Icon(Icons.flight),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _launchRapidURL,
                      child: const Text("Get free key here.",
                          style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          ElevatedButton.icon(
            onPressed: () {
              final ninjasKey = _apiKeyController.text.trim();
              final rapidKey = _rapidApiKeyController.text.trim();

              if (ninjasKey.isEmpty && rapidKey.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Please enter at least one API key.'),
                      backgroundColor: Colors.orangeAccent),
                );
                return;
              }

              _saveSettings();
              FocusScope.of(context).unfocus();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('API Keys Saved Successfully!'),
                    backgroundColor: Colors.green),
              );
            },
            icon: const Icon(Icons.save),
            label: const Text('Save API Keys', style: TextStyle(fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
          ),

          const SizedBox(height: 40),

          // ==========================================
          // CLOUD ACCOUNT SECTION
          // ==========================================
          StreamBuilder<User?>(
            stream: FirebaseAuth.instance.authStateChanges(),
            initialData: FirebaseAuth.instance.currentUser,
            builder: (context, snapshot) {
              final user = snapshot.data;

              if (user == null || user.isAnonymous) {
                return ListTile(
                  leading: const Icon(Icons.cloud_off,
                      color: Colors.orangeAccent, size: 32),
                  title: const Text('Secure Your Logbook',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text(
                      'Link an email to save your flights permanently in the cloud.'),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const AuthScreen()),
                      );
                    },
                    child: const Text('Sign Up / Login'),
                  ),
                );
              } else {
                // FIX: We wrapped the logged-in tile in a Column so we could add a second button beneath it!
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cloud_done,
                          color: Colors.green, size: 32),
                      title: const Text('Account Secured',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(user.email ?? 'Logged in'),
                      trailing: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Colors.redAccent),
                        ),
                        onPressed: () async {
                          bool confirm = await showDialog(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Log Out?'),
                                  content: const Text(
                                      'Are you sure you want to log out of your account?'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Cancel')),
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Log Out',
                                            style: TextStyle(
                                                color: Colors.redAccent))),
                                  ],
                                ),
                              ) ??
                              false;

                          if (confirm) {
                            await FirebaseAuth.instance.signOut();
                          }
                        },
                        child: const Text('Log Out'),
                      ),
                    ),

                    // --- NEW MANUAL SYNC BUTTON ---
                    ListTile(
                      leading: const Icon(Icons.sync, color: Colors.blueAccent),
                      title: const Text('Force Cloud Sync'),
                      subtitle: const Text(
                          'Manually push local changes and pull cloud data.'),
                      onTap: () async {
                        // 1. Show a loading spinner so the user knows it's working
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) =>
                              const Center(child: CircularProgressIndicator()),
                        );

                        // 2. Run the ultra-fast batch engines
                        await DatabaseHelper.instance.pushLocalFlightsToCloud();
                        await DatabaseHelper.instance.restoreDataFromCloud();

                        // 3. Close the spinner and show a success message!
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Sync Complete!'),
                              backgroundColor: Colors.green),
                        );
                      },
                    ),
                  ],
                );
              }
            },
          ),

          const Divider(height: 16),

          // ==========================================
          // SUPPORT & TIP JAR SECTION
          // ==========================================
          const Padding(
            padding: EdgeInsets.only(left: 16, bottom: 8),
            child: Text("Support",
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.blueAccent)),
          ),

          Card(
            color: Colors.blueAccent.withValues(alpha: 0.1),
            elevation: 0,
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.blueAccent.withValues(alpha: 0.5)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Support the Developer',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blueAccent,
                          fontSize: 16)),
                  const SizedBox(height: 8),
                  const Text(
                    'If this free app helps you log your flights, consider leaving a small tip to support ongoing development. Every beer counts!',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final Uri url = Uri.parse(
                          'https://www.buymeacoffee.com/pilot_diarium');
                      if (!await launchUrl(url,
                          mode: LaunchMode.externalApplication)) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Could not open browser.')));
                        }
                      }
                    },
                    icon: const Icon(Icons.sports_bar,
                        color: Colors.orangeAccent),
                    label: const Text('Buy me a Beer'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white10,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Colors.white12),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTipIcon(
                          icon: Icons.currency_bitcoin,
                          color: Colors.orange,
                          label: 'BTC',
                          onTap: () async {
                            await Clipboard.setData(const ClipboardData(
                                text:
                                    'bc1qh4glz6fra76zy6s2sjvx5wuh7d0js7d5p7pxyl'));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('BTC Address copied!'),
                                      backgroundColor: Colors.green));
                            }
                          }),
                      _buildTipIcon(
                          icon: Icons.currency_exchange,
                          color: Colors.purpleAccent,
                          label: 'ETH',
                          onTap: () async {
                            await Clipboard.setData(const ClipboardData(
                                text:
                                    '0xcDa025D7cbC9660cB7bafbE3319Bf9F54b6e7EC1'));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('ETH Address copied!'),
                                      backgroundColor: Colors.green));
                            }
                          }),
                      _buildTipIcon(
                          icon: Icons.account_balance_wallet,
                          color: Colors.amber,
                          label: 'BNB',
                          onTap: () async {
                            await Clipboard.setData(const ClipboardData(
                                text:
                                    '0xcDa025D7cbC9660cB7bafbE3319Bf9F54b6e7EC1'));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('BNB Address copied!'),
                                      backgroundColor: Colors.green));
                            }
                          }),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // --- HELPER WIDGET FOR TIP ICONS ---
  Widget _buildTipIcon(
      {required IconData icon,
      required Color color,
      required String label,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
