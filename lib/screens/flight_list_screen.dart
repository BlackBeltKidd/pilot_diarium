import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import '../core/currency_and_audit.dart';
import '../core/flight_time.dart';
import '../crypto/audit_chain_service.dart';
import '../database/database_helper.dart';
import '../main.dart';
import 'add_flight_screen.dart';
import 'aircraft_hangar_screen.dart';
import 'dashboard_screen.dart';
import 'flight_detail_screen.dart';
import 'settings_screen.dart';

typedef FlightRow = Map<String, dynamic>;
typedef FlightList = List<FlightRow>;
typedef FlightGroupMap = Map<String, FlightList>;

class FlightListScreen extends StatefulWidget {
  const FlightListScreen({super.key});

  @override
  State<FlightListScreen> createState() => _FlightListScreenState();
}

class _FlightListScreenState extends State<FlightListScreen> {
  FlightList _allFlights = [];
  FlightList _filteredFlights = [];
  bool _isLoading = true;
  bool _onlyNeedsReview = false;
  int _needsReviewCount = 0;
  String medicalExpStr = '';
  String bfrExpStr = '';
  int _totalMinutes = 0;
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

  int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;

  int _flightMinutes(FlightRow f) {
    if (f['totalTimeMin'] != null) {
      return int.tryParse(f['totalTimeMin'].toString()) ?? 0;
    }
    return FlightTime.parseToMinutes(f['totalTime']);
  }

  List<dynamic> _parseAuditWarnings(FlightRow f) {
    final raw = f['auditWarningsJson']?.toString().trim() ?? '';
    if (raw.isEmpty || raw == '[]') return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {}
    return const [];
  }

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
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Medical Certificate'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'When was your FAA Medical Exam?',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(
                        selectedExamDate == null
                            ? 'Select Exam Date'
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
                      if (val != null) {
                        setDialogState(() => selectedClass = val);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Age at time of exam:',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Under 40'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Over 40'),
                      ),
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
                          final expirationDate = calculateMedicalExpiration(
                            selectedExamDate!,
                            selectedClass,
                            isOver40,
                          );
                          final formattedExp =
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
          },
        );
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
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Flight Review (BFR)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'When did you complete your last Flight Review?',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(
                        selectedBfrDate == null
                            ? 'Select Endorsement Date'
                            : DateFormat('MMM dd, yyyy')
                                .format(selectedBfrDate!),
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
                    'The app will automatically calculate 24 calendar months.',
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
                          final expirationDate = DateTime(
                            selectedBfrDate!.year,
                            selectedBfrDate!.month + 24 + 1,
                            0,
                          );
                          final formattedExp =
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
          },
        );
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
    int totalMin = 0;
    int flagged = 0;

    for (final f in flights) {
      totalMin += _flightMinutes(f);
      if (_parseAuditWarnings(f).isNotEmpty) {
        flagged++;
      }
    }

    if (!mounted) return;
    setState(() {
      _allFlights = flights;
      _totalMinutes = totalMin;
      _needsReviewCount = flagged;
      if (flagged == 0) _onlyNeedsReview = false;
      _isLoading = false;
    });
    _runFilter();
  }

  void _runFilter() {
    FlightList results = _allFlights;
    final enteredKeyword = _searchController.text.toLowerCase();

    if (_onlyNeedsReview) {
      results =
          results.where((f) => _parseAuditWarnings(f).isNotEmpty).toList();
    }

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
        final flightDate =
            DateTime.tryParse(flight['date'].toString()) ?? DateTime(1900);
        return flightDate.year == _selectedSearchDate!.year &&
            flightDate.month == _selectedSearchDate!.month &&
            flightDate.day == _selectedSearchDate!.day;
      }).toList();
    }

    setState(() => _filteredFlights = results);
  }

  void _showAuditFindingsDialog(FlightRow flight, List<dynamic> warnings) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.fact_check, color: Colors.amberAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Audit Flags: ${flight['departure']} ➔ ${flight['arrival']}',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: warnings.map((item) {
            final isError =
                (item is Map ? item['severity'] : null)?.toString() == 'error';
            final msg =
                (item is Map ? item['message'] : item)?.toString() ?? '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isError ? Icons.error_outline : Icons.warning_amber_rounded,
                    color: isError ? Colors.redAccent : Colors.amberAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(msg, style: const TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final changed = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddFlightScreen(existingFlight: flight),
                ),
              );
              if (changed == true) _loadFlights();
            },
            child: const Text('Fix Flight'),
          ),
        ],
      ),
    );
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
        return StatefulBuilder(
          builder: (context, setDialogState) {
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
                    final normalizedDay =
                        DateTime(day.year, day.month, day.day);
                    return flightDates.contains(normalizedDay)
                        ? ['flight']
                        : [];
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
          },
        );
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
    final totalDec = FlightTime.formatTotalDecimal([_totalMinutes]);
    final totalHm = FlightTime.formatHHMM(_totalMinutes);

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _showStatsDialog,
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
                      _buildStat('Flights', _allFlights.length.toString()),
                      _buildStat('Total Hours', totalDec, subValue: totalHm),
                    ],
                  ),
                ),
                if (_needsReviewCount > 0)
                  InkWell(
                    onTap: () {
                      setState(() => _onlyNeedsReview = !_onlyNeedsReview);
                      _runFilter();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      color: _onlyNeedsReview
                          ? Colors.amber.withValues(alpha: 0.28)
                          : Colors.amber.withValues(alpha: 0.14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.fact_check_outlined,
                            color: Colors.amberAccent,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _onlyNeedsReview
                                  ? 'Showing $_needsReviewCount flight(s) needing review (tap to show all)'
                                  : '$_needsReviewCount flight(s) flagged by Audit Engine • Tap to review',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            _onlyNeedsReview ? Icons.close : Icons.filter_list,
                            color: Colors.amberAccent,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => _runFilter(),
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
                          child: Text('No flights found. Tap the add icon!'),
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

  // --- THE EXPANDED AM I LEGAL & AUDIT DASHBOARD ---
  Future<void> _showStatsDialog() async {
    final prefs = await SharedPreferences.getInstance();
    AuditChainVerification chainStatus =
        await DatabaseHelper.instance.verifyAuditChain();

    final FlightGroupMap flightsByType = {};
    for (final f in _allFlights) {
      String type = f['aircraftType']?.toString().trim() ?? 'Unknown';
      if (type.isEmpty) type = 'Unknown';
      flightsByType.putIfAbsent(type, () => []).add(f);
    }

    final FlightGroupMap flightsByAirport = {};
    for (final f in _allFlights) {
      final Set<String> places = {};
      if (f['departure']?.toString().isNotEmpty == true) {
        places.add(f['departure'].toString().toUpperCase());
      }
      if (f['arrival']?.toString().isNotEmpty == true) {
        places.add(f['arrival'].toString().toUpperCase());
      }

      final route = f['route']?.toString() ?? '';
      if (route.isNotEmpty) {
        for (final r in route.split(RegExp(r'[\s,\-]+'))) {
          if (r.trim().isNotEmpty) places.add(r.trim().toUpperCase());
        }
      }
      for (final p in places) {
        flightsByAirport.putIfAbsent(p, () => []).add(f);
      }
    }

    final now = DateTime.now();
    int min7 = 0, min30 = 0, min90 = 0, min180 = 0, min365 = 0;
    int dayLdg90 = 0;
    int nightLdg90 = 0;

    for (final f in _allFlights) {
      final date = DateTime.tryParse(f['date'].toString()) ?? DateTime(1900);
      final daysAgo = now.difference(date).inDays;
      if (daysAgo < 0) continue;

      final mins = _flightMinutes(f);
      if (daysAgo <= 7) min7 += mins;
      if (daysAgo <= 30) min30 += mins;
      if (daysAgo <= 90) {
        min90 += mins;
        dayLdg90 += _asInt(f['dayLandings']);
        nightLdg90 += _asInt(f['nightLandings']);
      }
      if (daysAgo <= 180) min180 += mins;
      if (daysAgo <= 365) min365 += mins;
    }

    final IfrCurrencyResult ifrResult =
        RegulatoryEngine.evaluateFaaIfrCurrency(_allFlights);

    final bool isStudent = prefs.getBool('is_student') ?? false;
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
          final sigDate = DateTime.parse(result.first['date'].toString());
          final daysPassed = DateTime.now().difference(sigDate).inDays;
          soloDaysLeft = 90 - daysPassed;
          if (soloDaysLeft > 0) hasActiveSolo = true;
        } catch (_) {}
      }
      if (hasActiveSolo || _totalMinutes < 6000) {
        showSoloWidget = true;
      }
    }

    final sortedTypes = flightsByType.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final sortedAirports = flightsByAirport.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('$_logbookName Stats'),
              contentPadding: const EdgeInsets.only(top: 12),
              content: SizedBox(
                width: double.maxFinite,
                height: 560,
                child: DefaultTabController(
                  length: 4,
                  initialIndex: 1,
                  child: Column(
                    children: [
                      const TabBar(
                        enableFeedback: false,
                        isScrollable: true,
                        tabs: [
                          Tab(text: 'Recent'),
                          Tab(text: 'Am I Legal?'),
                          Tab(text: 'Aircraft'),
                          Tab(text: 'Airports'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // --- TAB 1: RECENT HOURS (EXACT MINUTES) ---
                            ListView(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              children: [
                                _buildRecentTile('Last 7 Days', min7),
                                _buildRecentTile('Last 30 Days', min30),
                                _buildRecentTile('Last 90 Days', min90),
                                _buildRecentTile('Last 6 Months', min180),
                                _buildRecentTile('Last 12 Months', min365),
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
                                      'Student Solo Privileges',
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
                                    title:
                                        const Text('90-Day Solo Endorsement'),
                                    subtitle: Text(
                                      hasActiveSolo
                                          ? 'Active: $soloDaysLeft Days Remaining'
                                          : 'EXPIRED OR MISSING (See Wallet)',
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
                                    'Certifications & Reviews',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                    ),
                                  ),
                                ),
                                _buildExpirationTile(
                                  'Medical Certificate',
                                  'Tap to set Exam Date',
                                  medicalExpStr,
                                  () async {
                                    await _showSmartMedicalDialog();
                                    setDialogState(() {});
                                  },
                                ),
                                _buildExpirationTile(
                                  'Flight Review',
                                  'FAR 61.56 (24 Calendar Months)',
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
                                    'Recent Flight Experience (FAR 61.57)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                    ),
                                  ),
                                ),
                                _buildCurrencyTile(
                                  'Passenger (Day)',
                                  '3 Day Landings in 90 Days',
                                  dayLdg90,
                                  3,
                                ),
                                const SizedBox(height: 8),
                                _buildCurrencyTile(
                                  'Passenger (Night)',
                                  '3 Night Full-Stop Landings in 90 Days',
                                  nightLdg90,
                                  3,
                                ),
                                const SizedBox(height: 8),
                                _buildFaaIfrTile(ifrResult),
                                const Divider(height: 24),
                                const Padding(
                                  padding: EdgeInsets.only(
                                    left: 16,
                                    top: 4,
                                    bottom: 8,
                                  ),
                                  child: Text(
                                    'Logbook Security (FAA AC 120-78B)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                    ),
                                  ),
                                ),
                                _buildLedgerIntegrityCard(
                                  chainStatus,
                                  onReverify: () async {
                                    final refreshed = await DatabaseHelper
                                        .instance
                                        .verifyAuditChain();
                                    setDialogState(
                                      () => chainStatus = refreshed,
                                    );
                                  },
                                ),
                              ],
                            ),

                            // --- TAB 3: AIRCRAFT ---
                            ListView.builder(
                              itemCount: sortedTypes.length,
                              itemBuilder: (context, i) {
                                final type = sortedTypes[i].key;
                                final flightsForType = sortedTypes[i].value;
                                final totalMin = flightsForType.fold<int>(
                                  0,
                                  (sum, f) => sum + _flightMinutes(f),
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
                                    '${flightsForType.length} flights logged',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${FlightTime.formatTotalDecimal([
                                              totalMin
                                            ])} hrs',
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

                            // --- TAB 4: AIRPORTS ---
                            ListView.builder(
                              itemCount: sortedAirports.length,
                              itemBuilder: (context, i) {
                                final airport = sortedAirports[i].key;
                                final flightsForAirport =
                                    sortedAirports[i].value;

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
                                        '${flightsForAirport.length} visits',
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
                                        builder: (context) =>
                                            AirportDetailScreen(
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
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFaaIfrTile(IfrCurrencyResult ifr) {
    final Color statusColor;
    final IconData statusIcon;
    final String badgeText;
    final String detailText;

    final fmt = DateFormat('MMM d, yyyy');
    switch (ifr.status) {
      case IfrStatus.current:
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        badgeText = 'CURRENT';
        detailText = ifr.currentThrough != null
            ? 'Current through ${fmt.format(ifr.currentThrough!.toLocal())}'
            : '6-calendar-month requirement met';
        break;
      case IfrStatus.gracePeriod:
        statusColor = Colors.orangeAccent;
        statusIcon = Icons.timelapse;
        badgeText = 'GRACE PERIOD';
        detailText = ifr.graceThrough != null
            ? 'Regain with safety pilot/sim by ${fmt.format(ifr.graceThrough!.toLocal())} (no IPC)'
            : 'In 6-month grace period (61.57(d))';
        break;
      case IfrStatus.ipcRequired:
        statusColor = Colors.redAccent;
        statusIcon = Icons.warning_rounded;
        badgeText = 'IPC REQUIRED';
        detailText = 'Instrument Proficiency Check required (FAR 61.57(d))';
        break;
    }

    final appProgress = (ifr.approachesIn6CalMonths / 6).clamp(0.0, 1.0);
    final holdMet = ifr.holdsIn6CalMonths >= 1;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(statusIcon, color: statusColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'IFR Currency (6 Cal. Months)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      detailText,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: appProgress,
              minHeight: 8,
              backgroundColor: Colors.white10,
              color: statusColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Approaches: ${ifr.approachesIn6CalMonths}/6  •  Holds: ${ifr.holdsIn6CalMonths}/1 ${holdMet ? "(OK)" : "(Needed)"}',
            style: TextStyle(fontSize: 12, color: statusColor),
          ),
        ],
      ),
    );
  }

  Widget _buildLedgerIntegrityCard(
    AuditChainVerification status, {
    required VoidCallback onReverify,
  }) {
    final color = status.isValid ? Colors.green : Colors.redAccent;
    final entryLabel = status.checkedEntries == 1 ? 'record' : 'records';

    return Card(
      elevation: 0,
      color: color.withValues(alpha: 0.08),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.4)),
      ),
      child: ListTile(
        enableFeedback: false,
        onTap: onReverify,
        leading: Icon(
          status.isValid ? Icons.verified_user : Icons.gpp_bad,
          color: color,
          size: 30,
        ),
        title: Text(
          status.isValid
              ? 'Logbook Verified & Intact'
              : 'Record Integrity Warning',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
        subtitle: Text(
          status.isValid
              ? '${status.checkedEntries} $entryLabel checked • No unauthorized changes\nTap to re-check'
              : 'One or more records may have been altered outside the app.\nTap info for audit details.',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.info_outline, color: Colors.white70, size: 20),
          tooltip: 'Audit Proof Details',
          onPressed: () => _showIntegrityDetailsDialog(status),
        ),
      ),
    );
  }

  void _showIntegrityDetailsDialog(AuditChainVerification status) {
    final shortCode = status.headHash.length > 16
        ? '${status.headHash.substring(0, 16)}...'
        : status.headHash;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          status.isValid ? 'Logbook Audit Protection' : 'Integrity Warning',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status.isValid
                  ? "Pilot's Diarium automatically seals every logged flight and edit to help meet FAA AC 120-78B electronic recordkeeping standards."
                  : 'A record mismatch was found during verification. This usually happens if the database file was edited externally.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Text(
              'Verified Entries: ${status.checkedEntries}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              status.isValid
                  ? 'Audit Seal ID: $shortCode'
                  : 'Issue Found At: Entry #${status.brokenAtSeq}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got It'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTile(String label, int minutes) {
    final dec = FlightTime.formatTotalDecimal([minutes]);
    final hm = FlightTime.formatHHMM(minutes);
    return ListTile(
      enableFeedback: false,
      leading: const Icon(Icons.schedule, color: Colors.blueAccent),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '$dec hrs',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          Text(
            hm,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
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
    String displayDate = 'Not Set';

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
          displayDate == 'Not Set' ? subtitle : 'Expires: $displayDate',
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (isExpired ? Colors.redAccent : Colors.green)
                .withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            isExpired ? 'EXPIRED' : 'VALID',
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
    final isCurrent = current >= required;
    final progress = (current / required).clamp(0.0, 1.0);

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
                isCurrent ? 'CURRENT' : 'EXPIRED',
                style: TextStyle(
                  color: isCurrent ? Colors.green : Colors.redAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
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
            '$current / $required logged',
            style: TextStyle(
              fontSize: 12,
              color: isCurrent ? Colors.green : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlightCard(FlightRow flight) {
    final dateStr = flight['date'].toString().split('T')[0];
    final warnings = _parseAuditWarnings(flight);
    final hrsText = FlightTime.formatTotalDecimal([_flightMinutes(flight)]);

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
        shape: warnings.isNotEmpty
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: Colors.amberAccent.withValues(alpha: 0.6),
                ),
              )
            : null,
        child: ListTile(
          title: Row(
            children: [
              Expanded(
                child: Text('${flight['departure']} ➔ ${flight['arrival']}'),
              ),
              if (warnings.isNotEmpty)
                InkWell(
                  onTap: () => _showAuditFindingsDialog(flight, warnings),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.amberAccent,
                          size: 14,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${warnings.length}',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          subtitle: Text('$dateStr • ${flight['aircraftId']}'),
          trailing: Text(
            '$hrsText hrs',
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
                        'Quick Actions',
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
                        final duplicatedData = FlightRow.from(flight);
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

  Widget _buildStat(String label, String value, {String? subValue}) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey)),
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        if (subValue != null)
          Text(
            subValue,
            style: const TextStyle(fontSize: 11, color: Colors.white54),
          ),
      ],
    );
  }
}

class AircraftTypeDetailScreen extends StatelessWidget {
  final String type;
  final FlightList flights;

  const AircraftTypeDetailScreen({
    super.key,
    required this.type,
    required this.flights,
  });

  int _flightMinutes(FlightRow f) {
    if (f['totalTimeMin'] != null) {
      return int.tryParse(f['totalTimeMin'].toString()) ?? 0;
    }
    return FlightTime.parseToMinutes(f['totalTime']);
  }

  @override
  Widget build(BuildContext context) {
    final FlightGroupMap flightsByTail = {};
    for (final f in flights) {
      String tail = f['aircraftId']?.toString().toUpperCase() ?? 'UNKNOWN';
      if (tail.isEmpty) tail = 'UNKNOWN';
      flightsByTail.putIfAbsent(tail, () => []).add(f);
    }
    final sortedTails = flightsByTail.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    return Scaffold(
      appBar: AppBar(title: Text('Type: $type')),
      body: ListView.builder(
        itemCount: sortedTails.length,
        itemBuilder: (context, i) {
          final tail = sortedTails[i].key;
          final tailFlights = sortedTails[i].value;
          final totalMin = tailFlights.fold<int>(
            0,
            (sum, f) => sum + _flightMinutes(f),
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
              subtitle: Text('${tailFlights.length} flights'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${FlightTime.formatTotalDecimal([totalMin])} hrs',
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
  final FlightList flights;

  const TailNumberDetailScreen({
    super.key,
    required this.tail,
    required this.flights,
  });

  int _mins(FlightRow f, String minKey, String legacyKey) {
    if (f[minKey] != null) return int.tryParse(f[minKey].toString()) ?? 0;
    return FlightTime.parseToMinutes(f[legacyKey]);
  }

  int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;

  Widget _buildTimeRow(String label, int minutes) {
    if (minutes <= 0) return const SizedBox.shrink();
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
            '${FlightTime.formatTotalDecimal([minutes])} hrs',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildCountRow(String label, int count) {
    if (count <= 0) return const SizedBox.shrink();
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
            count.toString(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalMin = flights.fold<int>(
        0, (s, f) => s + _mins(f, 'totalTimeMin', 'totalTime'));
    final picMin =
        flights.fold<int>(0, (s, f) => s + _mins(f, 'picMin', 'pic'));
    final sicMin =
        flights.fold<int>(0, (s, f) => s + _mins(f, 'sicMin', 'sic'));
    final nightMin =
        flights.fold<int>(0, (s, f) => s + _mins(f, 'nightMin', 'night'));
    final xcMin = flights.fold<int>(
        0, (s, f) => s + _mins(f, 'xcAllMin', 'crossCountry'));
    final actualInstMin = flights.fold<int>(
      0,
      (s, f) => s + _mins(f, 'actualInstMin', 'actualInstrument'),
    );
    final dayLdg = flights.fold<int>(0, (s, f) => s + _asInt(f['dayLandings']));
    final nightLdg =
        flights.fold<int>(0, (s, f) => s + _asInt(f['nightLandings']));

    return Scaffold(
      appBar: AppBar(title: Text('Aircraft: $tail')),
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
                      'Accumulated Data',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueAccent,
                      ),
                    ),
                    const Divider(height: 20),
                    _buildCountRow('Total Flights', flights.length),
                    _buildTimeRow('Total Time', totalMin),
                    _buildTimeRow('PIC Time', picMin),
                    _buildTimeRow('SIC Time', sicMin),
                    _buildTimeRow('Cross Country', xcMin),
                    _buildTimeRow('Night Time', nightMin),
                    _buildTimeRow('Actual Instrument', actualInstMin),
                    _buildCountRow('Day Landings', dayLdg),
                    _buildCountRow('Night Landings', nightLdg),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Flight History',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: flights.length,
                itemBuilder: (context, i) {
                  final f = flights[i];
                  final dateStr = f['date'].toString().split('T')[0];
                  final hrs = FlightTime.formatTotalDecimal(
                    [_mins(f, 'totalTimeMin', 'totalTime')],
                  );
                  return ListTile(
                    enableFeedback: false,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history, color: Colors.grey),
                    title: Text('${f['departure']} ➔ ${f['arrival']}'),
                    subtitle: Text(dateStr),
                    trailing: Text(
                      '$hrs hrs',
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
            ),
          ],
        ),
      ),
    );
  }
}

class AirportDetailScreen extends StatelessWidget {
  final String airport;
  final FlightList flights;

  const AirportDetailScreen({
    super.key,
    required this.airport,
    required this.flights,
  });

  int _flightMinutes(FlightRow f) {
    if (f['totalTimeMin'] != null) {
      return int.tryParse(f['totalTimeMin'].toString()) ?? 0;
    }
    return FlightTime.parseToMinutes(f['totalTime']);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('History: $airport')),
      body: flights.isEmpty
          ? const Center(child: Text('No flights found.'))
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8),
              itemCount: flights.length,
              itemBuilder: (context, i) {
                final flight = flights[i];
                final dateStr = flight['date'].toString().split('T')[0];
                final hrs =
                    FlightTime.formatTotalDecimal([_flightMinutes(flight)]);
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
                      '$hrs hrs',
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
