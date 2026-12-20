import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../database/database_helper.dart';
import '../main.dart';
import 'settings_screen.dart';
import 'add_flight_screen.dart';
import 'flight_detail_screen.dart';
import 'aircraft_hangar_screen.dart';
import 'dashboard_screen.dart';

class FlightListScreen extends StatefulWidget {
  const FlightListScreen({super.key});

  @override
  State<FlightListScreen> createState() => _FlightListScreenState();
}

class _FlightListScreenState extends State<FlightListScreen> {
  List<Map<String, dynamic>> _allFlights = [];
  List<Map<String, dynamic>> _filteredFlights = [];
  bool _isLoading = true;
  String medicalExpStr = '';
  String bfrExpStr = '';
  double _totalHours = 0.0;
  String _logbookName = "Pilot's Diarium";

  final TextEditingController _searchController = TextEditingController();
  DateTime? _selectedSearchDate;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  double _asDouble(dynamic val) =>
      double.tryParse(val?.toString() ?? '0') ?? 0.0;

  int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;

  // ==========================================
  // SMART COMPLIANCE LOGIC & LOADERS
  // ==========================================

  Future<void> _loadLegalData() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      medicalExpStr = prefs.getString('medical_exp') ?? '';
      bfrExpStr = prefs.getString('bfr_exp') ?? '';
    });
  }

  DateTime calculateMedicalExpiration(
    DateTime examDate,
    int medicalClass,
    bool isOver40,
  ) {
    int monthsToAdd = 0;
    if (medicalClass == 1) {
      monthsToAdd = isOver40 ? 6 : 12;
    } else if (medicalClass == 2) {
      monthsToAdd = 12;
    } else if (medicalClass == 3) {
      monthsToAdd = isOver40 ? 24 : 60;
    }
    return DateTime(examDate.year, examDate.month + monthsToAdd + 1, 0);
  }

  Future<void> _showSmartMedicalDialog() async {
    DateTime? selectedExamDate;
    int selectedClass = 3;
    bool isOver40 = false;

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Medical Certificate'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "When was your FAA Medical Exam?",
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(
                      selectedExamDate == null
                          ? "Select Exam Date"
                          : DateFormat('MMM dd, yyyy')
                              .format(selectedExamDate!),
                    ),
                    onPressed: () async {
                      final DateTime? picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedExamDate = picked);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  decoration: const InputDecoration(
                    labelText: 'Medical Class',
                    border: OutlineInputBorder(),
                  ),
                  initialValue: selectedClass,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1st Class')),
                    DropdownMenuItem(value: 2, child: Text('2nd Class')),
                    DropdownMenuItem(value: 3, child: Text('3rd Class')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedClass = val);
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  "Age at time of exam:",
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(value: false, label: Text('Under 40')),
                    ButtonSegment<bool>(value: true, label: Text('Over 40')),
                  ],
                  selected: {isOver40},
                  onSelectionChanged: (Set<bool> newSelection) {
                    setDialogState(() {
                      isOver40 = newSelection.first;
                    });
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: selectedExamDate == null
                    ? null
                    : () async {
                        DateTime expirationDate = calculateMedicalExpiration(
                          selectedExamDate!,
                          selectedClass,
                          isOver40,
                        );
                        String formattedExp =
                            DateFormat('yyyy-MM-dd').format(expirationDate);

                        await prefs.setString('medical_exp', formattedExp);
                        if (mounted) {
                          setState(() {
                            medicalExpStr = formattedExp;
                          });
                        }

                        if (context.mounted) Navigator.pop(context);
                      },
                child: const Text('Calculate & Save'),
              ),
            ],
          );
        });
      },
    );
  }

  Future<void> _showSmartBfrDialog() async {
    DateTime? selectedBfrDate;
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Flight Review (BFR)'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "When did you complete your last Flight Review?",
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(
                      selectedBfrDate == null
                          ? "Select Endorsement Date"
                          : DateFormat('MMM dd, yyyy').format(selectedBfrDate!),
                    ),
                    onPressed: () async {
                      final DateTime? picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedBfrDate = picked);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  "The app will automatically calculate 24 calendar months.",
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: selectedBfrDate == null
                    ? null
                    : () async {
                        DateTime expirationDate = DateTime(
                          selectedBfrDate!.year,
                          selectedBfrDate!.month + 24 + 1,
                          0,
                        );
                        String formattedExp =
                            DateFormat('yyyy-MM-dd').format(expirationDate);

                        await prefs.setString('bfr_exp', formattedExp);
                        if (mounted) {
                          setState(() {
                            bfrExpStr = formattedExp;
                          });
                        }

                        if (context.mounted) Navigator.pop(context);
                      },
                child: const Text('Calculate & Save'),
              ),
            ],
          );
        });
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _loadFlights();
    _loadLogbookName();
    _loadLegalData();
  }

  Future<void> _loadLogbookName() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _logbookName = prefs.getString('logbook_name') ?? "Pilot's Diarium";
    });
  }

  Future<void> _loadFlights() async {
    setState(() => _isLoading = true);
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();
    double hours = 0.0;
    for (var f in flights) {
      hours += _asDouble(f['totalTime']);
    }
    if (!mounted) return;
    setState(() {
      _allFlights = flights;
      _filteredFlights = flights;
      _totalHours = hours;
      _isLoading = false;
    });
    _runFilter();
  }

  void _runFilter() {
    List<Map<String, dynamic>> results = _allFlights;
    String enteredKeyword = _searchController.text.toLowerCase();

    if (enteredKeyword.isNotEmpty) {
      results = results.where((flight) {
        final tail = flight['aircraftId'].toString().toLowerCase();
        final dep = flight['departure'].toString().toLowerCase();
        final arr = flight['arrival'].toString().toLowerCase();
        return tail.contains(enteredKeyword) ||
            dep.contains(enteredKeyword) ||
            arr.contains(enteredKeyword);
      }).toList();
    }

    if (_selectedSearchDate != null) {
      results = results.where((flight) {
        DateTime flightDate =
            DateTime.tryParse(flight['date'].toString()) ?? DateTime(1900);
        return flightDate.year == _selectedSearchDate!.year &&
            flightDate.month == _selectedSearchDate!.month &&
            flightDate.day == _selectedSearchDate!.day;
      }).toList();
    }

    setState(() => _filteredFlights = results);
  }

  void _openFlightCalendar() {
    final Set<DateTime> flightDates = _allFlights.map((f) {
      final date = DateTime.tryParse(f['date'].toString()) ?? DateTime.now();
      return DateTime(date.year, date.month, date.day);
    }).toSet();

    DateTime focusedDay = _selectedSearchDate ?? DateTime.now();
    DateTime? selectedDay = _selectedSearchDate;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            contentPadding: const EdgeInsets.all(8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: TableCalendar(
                firstDay: DateTime(1900),
                lastDay: DateTime(2100),
                focusedDay: focusedDay,
                selectedDayPredicate: (day) => isSameDay(selectedDay, day),
                onDaySelected: (selected, focused) {
                  setDialogState(() {
                    selectedDay = selected;
                    focusedDay = focused;
                  });
                  Future.delayed(const Duration(milliseconds: 150), () {
                    if (context.mounted) Navigator.pop(context, selected);
                  });
                },
                eventLoader: (day) {
                  final normalizedDay = DateTime(day.year, day.month, day.day);
                  return flightDates.contains(normalizedDay) ? ['flight'] : [];
                },
                calendarStyle: const CalendarStyle(
                  todayDecoration: BoxDecoration(
                    color: Colors.white24,
                    shape: BoxShape.circle,
                  ),
                  selectedDecoration: BoxDecoration(
                    color: Colors.blueAccent,
                    shape: BoxShape.circle,
                  ),
                  markerDecoration: BoxDecoration(
                    color: Colors.orangeAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                headerStyle: const HeaderStyle(
                  formatButtonVisible: false,
                  titleCentered: true,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          );
        });
      },
    ).then((result) {
      if (result != null && result is DateTime) {
        setState(() => _selectedSearchDate = result);
        _runFilter();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: () {
            _showStatsDialog();
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _logbookName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down, color: Colors.white70),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.dashboard, color: Colors.blueAccent),
            tooltip: 'Pilot Dashboard',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DashboardScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.flight),
            tooltip: 'The Hangar',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AircraftHangarScreen(),
                ),
              );
              _loadFlights();
            },
          ),
          IconButton(
            icon: const Icon(Icons.file_download),
            tooltip: 'Import Data',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DataImportScreen(),
                ),
              );
              _loadFlights();
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SettingsScreen(),
                ),
              );

              _loadLogbookName();
              _loadFlights();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.blueAccent.withValues(alpha: 0.1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStat("Flights", _allFlights.length.toString()),
                      _buildStat("Total Hours", _totalHours.toStringAsFixed(1)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => _runFilter(),
                    decoration: InputDecoration(
                      labelText: _selectedSearchDate != null
                          ? 'Showing flights for ${_selectedSearchDate!.toString().split(' ')[0]}'
                          : 'Search Tail, Dept, or Arrv',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchController.text.isNotEmpty ||
                              _selectedSearchDate != null)
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _selectedSearchDate = null);
                                _runFilter();
                              },
                            ),
                          IconButton(
                            icon: Icon(
                              Icons.calendar_month,
                              color: _selectedSearchDate != null
                                  ? Colors.blueAccent
                                  : Colors.grey,
                            ),
                            onPressed: _openFlightCalendar,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _allFlights.isEmpty
                    ? const Expanded(
                        child: Center(
                          child: Text("No flights found. Tap the add icon!"),
                        ),
                      )
                    : Expanded(
                        child: Scrollbar(
                          controller: _scrollController,
                          interactive: true,
                          thickness: 8.0,
                          radius: const Radius.circular(10),
                          thumbVisibility: false,
                          child: ListView.builder(
                            controller: _scrollController,
                            itemCount: _filteredFlights.length,
                            itemBuilder: (context, index) {
                              final flight = _filteredFlights[index];
                              return _buildFlightCard(flight);
                            },
                          ),
                        ),
                      ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const AddFlightScreen(),
            ),
          );
          _loadFlights();
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  // --- THE EXPANDED AM I LEGAL DASHBOARD ---
  Future<void> _showStatsDialog() async {
    final prefs = await SharedPreferences.getInstance();

    Map<String, List<Map<String, dynamic>>> flightsByType = {};
    for (var f in _allFlights) {
      String type = f['aircraftType']?.toString().trim() ?? 'Unknown';
      if (type.isEmpty) type = 'Unknown';
      flightsByType.putIfAbsent(type, () => []).add(f);
    }

    Map<String, List<Map<String, dynamic>>> flightsByAirport = {};
    for (var f in _allFlights) {
      Set<String> places = {};
      if (f['departure']?.toString().isNotEmpty == true) {
        places.add(f['departure'].toString().toUpperCase());
      }
      if (f['arrival']?.toString().isNotEmpty == true) {
        places.add(f['arrival'].toString().toUpperCase());
      }

      String route = f['route']?.toString() ?? '';
      if (route.isNotEmpty) {
        route.split(RegExp(r'[\s,\-]+')).forEach((r) {
          if (r.trim().isNotEmpty) places.add(r.trim().toUpperCase());
        });
      }
      for (var p in places) {
        flightsByAirport.putIfAbsent(p, () => []).add(f);
      }
    }

    final now = DateTime.now();
    double hours7 = 0.0,
        hours30 = 0.0,
        hours90 = 0.0,
        hours180 = 0.0,
        hours365 = 0.0;
    int dayLdg90 = 0;
    int nightLdg90 = 0;
    int approaches180 = 0;
    int holds180 = 0;

    for (var f in _allFlights) {
      DateTime date = DateTime.tryParse(f['date'].toString()) ?? DateTime(1900);
      int daysAgo = now.difference(date).inDays;
      if (daysAgo < 0) continue;

      double time = _asDouble(f['totalTime']);

      if (daysAgo <= 7) hours7 += time;
      if (daysAgo <= 30) hours30 += time;
      if (daysAgo <= 90) {
        hours90 += time;
        dayLdg90 += _asInt(f['dayLandings']);
        nightLdg90 += _asInt(f['nightLandings']);
      }
      if (daysAgo <= 180) {
        hours180 += time;
        if (f['approach1']?.toString().trim().isNotEmpty == true) {
          approaches180++;
        }
        if (f['approach2']?.toString().trim().isNotEmpty == true) {
          approaches180++;
        }
        if (f['approach3']?.toString().trim().isNotEmpty == true) {
          approaches180++;
        }
        holds180 += _asInt(f['holds']);
      }
      if (daysAgo <= 365) hours365 += time;
    }

    bool isStudent = prefs.getBool('is_student') ?? false;
    bool showSoloWidget = false;
    bool hasActiveSolo = false;
    int soloDaysLeft = 0;

    if (isStudent) {
      await DatabaseHelper.instance.ensureEndorsementsTableExists();
      final db = await DatabaseHelper.instance.database;
      final result = await db.rawQuery('''
        SELECT date FROM endorsements 
        WHERE typeTitle LIKE 'A.5%'
           OR typeTitle LIKE 'A.6%'
           OR typeTitle LIKE 'A.7%'
           OR typeTitle LIKE 'Solo flight (%90-day%'
           OR typeTitle = 'Pre-solo flight training at night'
        ORDER BY date DESC LIMIT 1
      ''');

      if (result.isNotEmpty) {
        try {
          DateTime sigDate = DateTime.parse(result.first['date'].toString());
          int daysPassed = DateTime.now().difference(sigDate).inDays;
          soloDaysLeft = 90 - daysPassed;
          if (soloDaysLeft > 0) hasActiveSolo = true;
        } catch (_) {}
      }
      if (hasActiveSolo || _totalHours < 100) {
        showSoloWidget = true;
      }
    }

    var sortedTypes = flightsByType.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    var sortedAirports = flightsByAirport.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: Text("$_logbookName Stats"),
            contentPadding: const EdgeInsets.only(top: 12),
            content: SizedBox(
              width: double.maxFinite,
              height: 550,
              child: DefaultTabController(
                length: 4,
                initialIndex: 1,
                child: Column(
                  children: [
                    const TabBar(
                      enableFeedback: false,
                      isScrollable: true,
                      tabs: [
                        Tab(text: "Recent"),
                        Tab(text: "Am I Legal?"),
                        Tab(text: "Aircraft"),
                        Tab(text: "Airports")
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          // --- TAB 1: RECENT HOURS ---
                          ListView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            children: [
                              _buildRecentTile("Last 7 Days", hours7),
                              _buildRecentTile("Last 30 Days", hours30),
                              _buildRecentTile("Last 90 Days", hours90),
                              _buildRecentTile("Last 6 Months", hours180),
                              _buildRecentTile("Last 12 Months", hours365),
                            ],
                          ),

                          // --- TAB 2: AM I LEGAL? ---
                          ListView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            children: [
                              if (showSoloWidget) ...[
                                const Padding(
                                  padding: EdgeInsets.only(
                                    left: 16,
                                    top: 8,
                                    bottom: 8,
                                  ),
                                  child: Text(
                                    "Student Solo Privileges",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                    ),
                                  ),
                                ),
                                ListTile(
                                  leading: Icon(
                                    hasActiveSolo
                                        ? Icons.check_circle
                                        : Icons.warning_amber_rounded,
                                    color: hasActiveSolo
                                        ? Colors.green
                                        : Colors.redAccent,
                                    size: 32,
                                  ),
                                  title: const Text("90-Day Solo Endorsement"),
                                  subtitle: Text(
                                    hasActiveSolo
                                        ? "Active: $soloDaysLeft Days Remaining"
                                        : "EXPIRED OR MISSING (See Wallet)",
                                    style: TextStyle(
                                      color: hasActiveSolo
                                          ? Colors.grey
                                          : Colors.redAccent,
                                      fontWeight: hasActiveSolo
                                          ? FontWeight.normal
                                          : FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Divider(),
                              ],
                              const Padding(
                                padding: EdgeInsets.only(
                                  left: 16,
                                  top: 8,
                                  bottom: 8,
                                ),
                                child: Text(
                                  "Certifications & Reviews",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueAccent,
                                  ),
                                ),
                              ),
                              _buildExpirationTile(
                                "Medical Certificate",
                                "Tap to set Exam Date",
                                medicalExpStr,
                                () async {
                                  await _showSmartMedicalDialog();
                                  setDialogState(() {});
                                },
                              ),
                              _buildExpirationTile(
                                "Flight Review",
                                "FAR 61.56 (24 Calendar Months)",
                                bfrExpStr,
                                () async {
                                  await _showSmartBfrDialog();
                                  setDialogState(() {});
                                },
                              ),
                              const Divider(),
                              const Padding(
                                padding: EdgeInsets.only(
                                  left: 16,
                                  top: 8,
                                  bottom: 8,
                                ),
                                child: Text(
                                  "Recent Flight Experience (FAR 61.57)",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueAccent,
                                  ),
                                ),
                              ),
                              _buildCurrencyTile(
                                "Passenger (Day)",
                                "3 Day Landings in 90 Days",
                                dayLdg90,
                                3,
                              ),
                              const SizedBox(height: 8),
                              _buildCurrencyTile(
                                "Passenger (Night)",
                                "3 Night Landings in 90 Days",
                                nightLdg90,
                                3,
                              ),
                              const SizedBox(height: 8),
                              _buildCurrencyTile(
                                "IFR Currency",
                                "6 Approaches in 6 Months (Holds: $holds180)",
                                approaches180,
                                6,
                              ),
                            ],
                          ),

                          // 3. Aircraft
                          ListView.builder(
                            itemCount: sortedTypes.length,
                            itemBuilder: (context, i) {
                              final type = sortedTypes[i].key;
                              final flightsForType = sortedTypes[i].value;
                              double totalHours = flightsForType.fold(
                                0.0,
                                (sum, f) => sum + _asDouble(f['totalTime']),
                              );

                              return ListTile(
                                title: Text(
                                  type,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                subtitle: Text(
                                  "${flightsForType.length} flights logged",
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      "${totalHours.toStringAsFixed(1)} hrs",
                                      style: const TextStyle(
                                        color: Colors.blueAccent,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey,
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          AircraftTypeDetailScreen(
                                        type: type,
                                        flights: flightsForType,
                                      ),
                                    ),
                                  ).then((_) => _loadFlights());
                                },
                              );
                            },
                          ),

                          // 4. Airports
                          ListView.builder(
                            itemCount: sortedAirports.length,
                            itemBuilder: (context, i) {
                              final airport = sortedAirports[i].key;
                              final flightsForAirport = sortedAirports[i].value;

                              return ListTile(
                                leading: const Icon(
                                  Icons.location_on,
                                  color: Colors.blueGrey,
                                ),
                                title: Text(
                                  airport,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      "${flightsForAirport.length} visits",
                                      style: const TextStyle(
                                        color: Colors.blueAccent,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey,
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => AirportDetailScreen(
                                        airport: airport,
                                        flights: flightsForAirport,
                                      ),
                                    ),
                                  ).then((_) => _loadFlights());
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    )
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              )
            ],
          );
        });
      },
    );
  }

  Widget _buildRecentTile(String label, double hours) {
    return ListTile(
      enableFeedback: false,
      leading: const Icon(Icons.schedule, color: Colors.blueAccent),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      trailing: Text(
        "${hours.toStringAsFixed(1)} hrs",
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildExpirationTile(
    String title,
    String subtitle,
    String dateStr,
    VoidCallback onTap,
  ) {
    bool isExpired = true;
    String displayDate = "Not Set";

    if (dateStr.isNotEmpty) {
      final parsed = DateTime.tryParse(dateStr);
      if (parsed != null) {
        final expDate =
            DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59);
        isExpired = DateTime.now().isAfter(expDate);
        displayDate = DateFormat('MMM d, yyyy').format(expDate);
      }
    }

    return Card(
      elevation: 0,
      color: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: ListTile(
        enableFeedback: false,
        onTap: onTap,
        leading: Icon(
          isExpired ? Icons.warning_rounded : Icons.verified_user,
          color: isExpired ? Colors.redAccent : Colors.green,
          size: 32,
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          displayDate == "Not Set" ? subtitle : "Expires: $displayDate",
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (isExpired ? Colors.redAccent : Colors.green)
                .withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            isExpired ? "EXPIRED" : "VALID",
            style: TextStyle(
              color: isExpired ? Colors.redAccent : Colors.green,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrencyTile(
    String title,
    String subtitle,
    int current,
    int required,
  ) {
    bool isCurrent = current >= required;
    double progress = (current / required).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCurrent ? Icons.check_circle : Icons.warning_rounded,
                color: isCurrent ? Colors.green : Colors.redAccent,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Text(
                isCurrent ? "CURRENT" : "EXPIRED",
                style: TextStyle(
                  color: isCurrent ? Colors.green : Colors.redAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              )
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white10,
              color: isCurrent ? Colors.green : Colors.orangeAccent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "$current / $required logged",
            style: TextStyle(
              fontSize: 12,
              color: isCurrent ? Colors.green : Colors.grey,
            ),
          )
        ],
      ),
    );
  }

  Widget _buildFlightCard(Map<String, dynamic> flight) {
    final dateStr = flight['date'].toString().split('T')[0];

    return Dismissible(
      key: Key(flight['id'].toString()),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20.0),
        color: Colors.redAccent,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Flight?'),
            content: const Text('Are you sure? This cannot be undone.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
            ],
          ),
        );
      },
      onDismissed: (direction) async {
        await DatabaseHelper.instance.deleteFlight(flight['id']);
        _loadFlights();
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Flight deleted')));
        }
      },
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: ListTile(
          title: Text('${flight['departure']} ➔ ${flight['arrival']}'),
          subtitle: Text('$dateStr • ${flight['aircraftId']}'),
          trailing: Text(
            '${flight['totalTime']} hrs',
            style: const TextStyle(
              color: Colors.blueAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
          onTap: () async {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FlightDetailScreen(flight: flight),
              ),
            );
            if (result == true) _loadFlights();
          },
          onLongPress: () {
            showModalBottomSheet(
              context: context,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              builder: (context) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 16.0, bottom: 8.0),
                      child: Text(
                        "Quick Actions",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[400],
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.flight_takeoff,
                        color: Colors.green,
                      ),
                      title: const Text('Next Leg'),
                      subtitle: const Text(
                        'Start a new flight from this arrival airport',
                      ),
                      onTap: () async {
                        Navigator.pop(context);
                        final nextLegData = {
                          'aircraftId': flight['aircraftId'],
                          'aircraftType': flight['aircraftType'],
                          'departure': flight['arrival'],
                        };
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                AddFlightScreen(existingFlight: nextLegData),
                          ),
                        );
                        _loadFlights();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.copy, color: Colors.orange),
                      title: const Text('Duplicate Flight'),
                      subtitle: const Text('Copy everything exactly as is'),
                      onTap: () async {
                        Navigator.pop(context);
                        final duplicatedData =
                            Map<String, dynamic>.from(flight);
                        duplicatedData.remove('id');
                        duplicatedData.remove('instructorSignaturePath');

                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                AddFlightScreen(existingFlight: duplicatedData),
                          ),
                        );
                        _loadFlights();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStat(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey)),
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

class AircraftTypeDetailScreen extends StatelessWidget {
  final String type;
  final List<Map<String, dynamic>> flights;
  const AircraftTypeDetailScreen({
    super.key,
    required this.type,
    required this.flights,
  });

  double _asDouble(dynamic val) =>
      double.tryParse(val?.toString() ?? '0') ?? 0.0;

  @override
  Widget build(BuildContext context) {
    Map<String, List<Map<String, dynamic>>> flightsByTail = {};
    for (var f in flights) {
      String tail = f['aircraftId']?.toString().toUpperCase() ?? 'UNKNOWN';
      if (tail.isEmpty) tail = 'UNKNOWN';
      flightsByTail.putIfAbsent(tail, () => []).add(f);
    }
    var sortedTails = flightsByTail.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    return Scaffold(
      appBar: AppBar(title: Text("Type: $type")),
      body: ListView.builder(
        itemCount: sortedTails.length,
        itemBuilder: (context, i) {
          final tail = sortedTails[i].key;
          final tailFlights = sortedTails[i].value;
          double totalHours = tailFlights.fold(
            0.0,
            (sum, f) => sum + _asDouble(f['totalTime']),
          );

          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: ListTile(
              leading: const Icon(Icons.flight, color: Colors.blueAccent),
              title: Text(
                tail,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  letterSpacing: 1.2,
                ),
              ),
              subtitle: Text("${tailFlights.length} flights"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "${totalHours.toStringAsFixed(1)} hrs",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.grey),
                ],
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => TailNumberDetailScreen(
                      tail: tail,
                      flights: tailFlights,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class TailNumberDetailScreen extends StatelessWidget {
  final String tail;
  final List<Map<String, dynamic>> flights;
  const TailNumberDetailScreen({
    super.key,
    required this.tail,
    required this.flights,
  });

  double _asDouble(dynamic val) =>
      double.tryParse(val?.toString() ?? '0') ?? 0.0;

  int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;

  Widget _buildStatRow(String label, double value, {bool isInt = false}) {
    if (value == 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 16, color: Colors.white70),
          ),
          Text(
            isInt ? value.toInt().toString() : value.toStringAsFixed(1),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double totalTime =
        flights.fold(0.0, (s, f) => s + _asDouble(f['totalTime']));
    double pic = flights.fold(0.0, (s, f) => s + _asDouble(f['pic']));
    double sic = flights.fold(0.0, (s, f) => s + _asDouble(f['sic']));
    double night = flights.fold(0.0, (s, f) => s + _asDouble(f['night']));
    double xc = flights.fold(0.0, (s, f) => s + _asDouble(f['crossCountry']));
    double actualInst =
        flights.fold(0.0, (s, f) => s + _asDouble(f['actualInstrument']));
    int dayLdg = flights.fold(0, (s, f) => s + _asInt(f['dayLandings']));
    int nightLdg = flights.fold(0, (s, f) => s + _asInt(f['nightLandings']));

    return Scaffold(
      appBar: AppBar(title: Text("Aircraft: $tail")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Accumulated Data",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueAccent,
                      ),
                    ),
                    const Divider(height: 20),
                    _buildStatRow(
                      "Total Flights",
                      flights.length.toDouble(),
                      isInt: true,
                    ),
                    _buildStatRow("Total Time", totalTime),
                    _buildStatRow("PIC Time", pic),
                    _buildStatRow("SIC Time", sic),
                    _buildStatRow("Cross Country", xc),
                    _buildStatRow("Night Time", night),
                    _buildStatRow("Actual Instrument", actualInst),
                    _buildStatRow(
                      "Day Landings",
                      dayLdg.toDouble(),
                      isInt: true,
                    ),
                    _buildStatRow(
                      "Night Landings",
                      nightLdg.toDouble(),
                      isInt: true,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              "Flight History",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: flights.length,
                itemBuilder: (context, i) {
                  final f = flights[i];
                  final dateStr = f['date'].toString().split('T')[0];
                  return ListTile(
                    enableFeedback: false,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history, color: Colors.grey),
                    title: Text('${f['departure']} ➔ ${f['arrival']}'),
                    subtitle: Text(dateStr),
                    trailing: Text(
                      '${f['totalTime']} hrs',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => FlightDetailScreen(flight: f),
                        ),
                      );
                    },
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}

class AirportDetailScreen extends StatelessWidget {
  final String airport;
  final List<Map<String, dynamic>> flights;
  const AirportDetailScreen({
    super.key,
    required this.airport,
    required this.flights,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("History: $airport")),
      body: flights.isEmpty
          ? const Center(child: Text("No flights found."))
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8),
              itemCount: flights.length,
              itemBuilder: (context, i) {
                final flight = flights[i];
                final dateStr = flight['date'].toString().split('T')[0];
                return Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: ListTile(
                    leading: const Icon(
                      Icons.location_on,
                      color: Colors.blueAccent,
                    ),
                    title:
                        Text('${flight['departure']} ➔ ${flight['arrival']}'),
                    subtitle: Text(
                      '$dateStr • ${flight['aircraftId']} (${flight['aircraftType']})',
                    ),
                    trailing: Text(
                      '${flight['totalTime']} hrs',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              FlightDetailScreen(flight: flight),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}
