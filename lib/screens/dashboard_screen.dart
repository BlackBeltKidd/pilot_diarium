import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/flight_time.dart';
import '../database/database_helper.dart';
import 'frat_screen.dart';

typedef FlightRow = Map<String, dynamic>;
typedef MinuteBuckets = Map<String, int>;

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;
  String _logbookName = 'My Logbook';

  // High-Level Stats (exact integer minutes)
  int _totalMin = 0;
  int _picMin = 0;
  int _totalLandings = 0;

  // Detailed Analytics Stats (exact integer minutes)
  int _sicMin = 0;
  int _dualReceivedMin = 0;
  int _dualGivenMin = 0;
  int _nightMin = 0;
  int _actualInstMin = 0;
  int _simInstMin = 0;

  // Dynamic Chart Stats (exact integer minutes)
  MinuteBuckets _minByClass = {};
  MinuteBuckets _minByType = {};
  MinuteBuckets _minByEngine = {};

  String _chartMode = 'Type';
  bool _isPieChart = true;

  final List<Color> _chartColors = [
    Colors.blueAccent,
    Colors.orangeAccent,
    Colors.purpleAccent,
    Colors.greenAccent,
    Colors.redAccent,
    Colors.tealAccent,
    Colors.indigoAccent,
    Colors.amberAccent,
    Colors.pinkAccent,
  ];

  @override
  void initState() {
    super.initState();
    _loadLogbookName();
    _loadAnalytics();
  }

  Future<void> _loadLogbookName() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _logbookName = prefs.getString('logbook_name') ?? 'My Logbook';
    });
  }

  int _mins(FlightRow f, String minKey, String legacyKey) {
    if (f[minKey] != null) return int.tryParse(f[minKey].toString()) ?? 0;
    return FlightTime.parseToMinutes(f[legacyKey]);
  }

  Future<void> _loadAnalytics() async {
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();

    int total = 0, pic = 0, sic = 0;
    int dualR = 0, dualG = 0, night = 0, actualI = 0, simI = 0;
    int landings = 0;

    final MinuteBuckets tempClass = {};
    final MinuteBuckets tempType = {};
    final MinuteBuckets tempEngine = {};

    for (final f in flights) {
      final t = _mins(f, 'totalTimeMin', 'totalTime');
      final p = _mins(f, 'picMin', 'pic');
      final s = _mins(f, 'sicMin', 'sic');
      final dr = _mins(f, 'dualReceivedMin', 'dualReceived');
      final dg = _mins(f, 'dualGivenMin', 'dualGiven');
      final n = _mins(f, 'nightMin', 'night');
      final ai = _mins(f, 'actualInstMin', 'actualInstrument');
      final si = _mins(f, 'simInstMin', 'simulatedInstrument');

      final lDay = int.tryParse(f['dayLandings']?.toString() ?? '0') ?? 0;
      final lNight = int.tryParse(f['nightLandings']?.toString() ?? '0') ?? 0;

      String aClass = f['aircraftClass']?.toString().trim() ?? '';
      String aType = f['aircraftType']?.toString().trim() ?? '';
      String aEngine = f['engineType']?.toString().trim() ?? '';

      if (aClass.isEmpty) aClass = 'Unknown Class';
      if (aType.isEmpty) aType = 'Unknown Type';
      if (aEngine.isEmpty) aEngine = 'Unknown Engine';

      total += t;
      pic += p;
      sic += s;
      dualR += dr;
      dualG += dg;
      night += n;
      actualI += ai;
      simI += si;
      landings += (lDay + lNight);

      if (t > 0) {
        tempClass[aClass] = (tempClass[aClass] ?? 0) + t;
        tempType[aType] = (tempType[aType] ?? 0) + t;
        tempEngine[aEngine] = (tempEngine[aEngine] ?? 0) + t;
      }
    }

    if (!mounted) return;
    setState(() {
      _minByClass = _sortMap(tempClass);
      _minByType = _sortMap(tempType);
      _minByEngine = _sortMap(tempEngine);

      _totalMin = total;
      _picMin = pic;
      _sicMin = sic;
      _dualReceivedMin = dualR;
      _dualGivenMin = dualG;
      _nightMin = night;
      _actualInstMin = actualI;
      _simInstMin = simI;
      _totalLandings = landings;
      _isLoading = false;
    });
  }

  MinuteBuckets _sortMap(MinuteBuckets map) {
    final entries = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }

  Widget _buildStatRow(String title, int minutes, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 12),
              Text(title, style: const TextStyle(fontSize: 16)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                FlightTime.formatTotalDecimal([minutes]),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                FlightTime.formatHHMM(minutes),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    MinuteBuckets currentData = _minByClass;
    if (_chartMode == 'Type') currentData = _minByType;
    if (_chartMode == 'Engine') currentData = _minByEngine;

    return Scaffold(
      appBar: AppBar(
        title: Text('$_logbookName Dashboard'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.shield_outlined, color: Colors.greenAccent),
            tooltip: 'Preflight Risk Check (PAVE)',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const FratScreen()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAnalytics,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // --- PREFLIGHT SAFETY COPILOT CARD ---
                  Card(
                    color: Colors.green.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: Colors.greenAccent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.green,
                        child: Icon(Icons.shield, color: Colors.white),
                      ),
                      title: const Text(
                        'Preflight Risk Check (PAVE)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        'Auto-checks your 90-day recency, Personal Minimums & live destination METAR',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const FratScreen(),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Text(
                    'Flight Experience',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  // --- TOP SUMMARY CARDS ---
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          'Total Hours',
                          FlightTime.formatTotalDecimal([_totalMin]),
                          Icons.schedule,
                          Colors.blueAccent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          'PIC Hours',
                          FlightTime.formatTotalDecimal([_picMin]),
                          Icons.star,
                          Colors.orangeAccent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          'Landings',
                          _totalLandings.toString(),
                          Icons.flight_land,
                          Colors.green,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 36),

                  // --- DYNAMIC CHART SECTION ---
                  if (_totalMin > 0) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Time Breakdown',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                _isPieChart ? Icons.bar_chart : Icons.pie_chart,
                                color: Colors.blueAccent,
                              ),
                              tooltip: 'Toggle Chart Type',
                              onPressed: () {
                                setState(() {
                                  _isPieChart = !_isPieChart;
                                });
                              },
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _chartMode,
                                  icon: const Icon(
                                    Icons.arrow_drop_down,
                                    color: Colors.blueAccent,
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'Type',
                                      child: Text('By Model'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'Class',
                                      child: Text('By Class'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'Engine',
                                      child: Text('By Engine'),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _chartMode = val);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 250,
                      child: _isPieChart
                          ? PieChart(
                              PieChartData(
                                sectionsSpace: 4,
                                centerSpaceRadius: 50,
                                sections: _buildPieChartSections(currentData),
                              ),
                            )
                          : _buildBarChart(currentData),
                    ),
                    const SizedBox(height: 32),
                    _buildDynamicLegend(currentData),
                    const SizedBox(height: 40),
                    const Divider(),
                    const SizedBox(height: 24),
                    const Text(
                      'Command Time',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow(
                              'Pilot in Command (PIC)',
                              _picMin,
                              Icons.person,
                              Colors.green,
                            ),
                            const Divider(),
                            _buildStatRow(
                              'Second in Command (SIC)',
                              _sicMin,
                              Icons.person_outline,
                              Colors.lightGreen,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Training & Instruction',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow(
                              'Dual Received',
                              _dualReceivedMin,
                              Icons.school,
                              Colors.orange,
                            ),
                            const Divider(),
                            _buildStatRow(
                              'Dual Given',
                              _dualGivenMin,
                              Icons.history_edu,
                              Colors.deepOrange,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Conditions',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow(
                              'Night Time',
                              _nightMin,
                              Icons.nights_stay,
                              Colors.indigoAccent,
                            ),
                            const Divider(),
                            _buildStatRow(
                              'Actual Instrument',
                              _actualInstMin,
                              Icons.cloud,
                              Colors.grey,
                            ),
                            const Divider(),
                            _buildStatRow(
                              'Simulated Instrument',
                              _simInstMin,
                              Icons.visibility_off,
                              Colors.blueGrey,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ] else ...[
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 40.0),
                        child: Text(
                          'Log some flights to see your analytics!',
                          style: TextStyle(color: Colors.grey, fontSize: 16),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildPieChartSections(MinuteBuckets currentData) {
    if (currentData.isEmpty) return [];

    int totalTracked = currentData.values.fold(0, (sum, val) => sum + val);
    if (totalTracked == 0) totalTracked = 1;

    final List<PieChartSectionData> sections = [];
    int colorIndex = 0;

    currentData.forEach((key, mins) {
      if (mins > 0) {
        final sliceColor = _chartColors[colorIndex % _chartColors.length];
        final percentage = (mins / totalTracked) * 100;
        final titleText =
            percentage > 4 ? '${percentage.toStringAsFixed(0)}%' : '';

        sections.add(
          PieChartSectionData(
            color: sliceColor,
            value: FlightTime.minutesToDecimalDouble(mins),
            title: titleText,
            radius: 60,
            titleStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        );
        colorIndex++;
      }
    });

    return sections;
  }

  Widget _buildBarChart(MinuteBuckets currentData) {
    if (currentData.isEmpty) return const SizedBox.shrink();

    final keys = currentData.keys.toList();
    final List<BarChartGroupData> barGroups = [];
    int colorIndex = 0;

    for (int i = 0; i < keys.length; i++) {
      final mins = currentData[keys[i]]!;
      if (mins > 0) {
        barGroups.add(
          BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: FlightTime.minutesToDecimalDouble(mins),
                color: _chartColors[colorIndex % _chartColors.length],
                width: 20,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ],
          ),
        );
        colorIndex++;
      }
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.only(top: 16),
        width: max(MediaQuery.of(context).size.width - 32, keys.length * 60.0),
        child: BarChart(
          BarChartData(
            alignment: BarChartAlignment.spaceAround,
            barGroups: barGroups,
            gridData: const FlGridData(show: true, drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  getTitlesWidget: (value, meta) {
                    if (value == value.toInt()) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: Text(
                          value.toInt().toString(),
                          style:
                              const TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index >= 0 && index < keys.length) {
                      String text = keys[index];
                      if (text.length > 7) text = '${text.substring(0, 6)}..';
                      return Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          text,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white70,
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDynamicLegend(MinuteBuckets currentData) {
    int colorIndex = 0;

    return Wrap(
      spacing: 16,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: currentData.entries.where((e) => e.value > 0).map((entry) {
        final c = _chartColors[colorIndex % _chartColors.length];
        colorIndex++;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c),
            ),
            const SizedBox(width: 6),
            Text(
              '${entry.key} (${FlightTime.formatTotalDecimal([entry.value])}h)',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        );
      }).toList(),
    );
  }
}
