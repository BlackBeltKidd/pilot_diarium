import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;
  String _logbookName = "My Logbook";

  // High-Level Stats
  double _totalHours = 0;
  double _picHours = 0;
  int _totalLandings = 0;

  // --- NEW: Detailed Analytics Stats ---
  double _sicHours = 0;
  double _dualReceived = 0;
  double _dualGiven = 0;
  double _nightHours = 0;
  double _actualInst = 0;
  double _simInst = 0;

  // Dynamic Chart Stats
  Map<String, double> _hoursByClass = {};
  Map<String, double> _hoursByType = {};
  Map<String, double> _hoursByEngine = {};

  // Controls what the chart shows
  String _chartMode = 'Type';
  bool _isPieChart = true;

  // A premium color palette for dynamic charts
  final List<Color> _chartColors = [
    Colors.blueAccent,
    Colors.orangeAccent,
    Colors.purpleAccent,
    Colors.greenAccent,
    Colors.redAccent,
    Colors.tealAccent,
    Colors.indigoAccent,
    Colors.amberAccent,
    Colors.pinkAccent
  ];

  @override
  void initState() {
    super.initState();
    _loadLogbookName();
    _loadAnalytics();
  }

  Future<void> _loadLogbookName() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _logbookName = prefs.getString('logbook_name') ?? "My Logbook";
    });
  }

  Future<void> _loadAnalytics() async {
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();

    double total = 0, pic = 0, sic = 0;
    double dualR = 0, dualG = 0, night = 0, actualI = 0, simI = 0;
    int landings = 0;

    Map<String, double> tempClass = {};
    Map<String, double> tempType = {};
    Map<String, double> tempEngine = {};

    for (var f in flights) {
      // Base Stats
      double t = double.tryParse(f['totalTime']?.toString() ?? '0') ?? 0;
      double p = double.tryParse(f['pic']?.toString() ?? '0') ?? 0;
      int lDay = int.tryParse(f['dayLandings']?.toString() ?? '0') ?? 0;
      int lNight = int.tryParse(f['nightLandings']?.toString() ?? '0') ?? 0;

      // Detailed Stats (Ensure these match your database column names!)
      double s = double.tryParse(
              (f['sic'] ?? f['secondInCommand'])?.toString() ?? '0') ??
          0;
      double dr = double.tryParse(
              (f['dualReceived'] ?? f['dual_received'])?.toString() ?? '0') ??
          0;
      double dg = double.tryParse(
              (f['dualGiven'] ?? f['dual_given'])?.toString() ?? '0') ??
          0;
      double n =
          double.tryParse((f['night'] ?? f['nightTime'])?.toString() ?? '0') ??
              0;
      double ai = double.tryParse(
              (f['actualInstrument'] ?? f['actual_instrument'])?.toString() ??
                  '0') ??
          0;
      double si = double.tryParse(
              (f['simulatedInstrument'] ?? f['simulated_instrument'])
                      ?.toString() ??
                  '0') ??
          0;

      String aClass = f['aircraftClass']?.toString().trim() ?? '';
      String aType = f['aircraftType']?.toString().trim() ?? '';
      String aEngine = f['engineType']?.toString().trim() ?? '';

      if (aClass.isEmpty) aClass = 'Unknown Class';
      if (aType.isEmpty) aType = 'Unknown Type';
      if (aEngine.isEmpty) aEngine = 'Unknown Engine';

      // Aggregate totals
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

    setState(() {
      _hoursByClass = _sortMap(tempClass);
      _hoursByType = _sortMap(tempType);
      _hoursByEngine = _sortMap(tempEngine);

      _totalHours = total;
      _picHours = pic;
      _sicHours = sic;
      _dualReceived = dualR;
      _dualGiven = dualG;
      _nightHours = night;
      _actualInst = actualI;
      _simInst = simI;
      _totalLandings = landings;
      _isLoading = false;
    });
  }

  Map<String, double> _sortMap(Map<String, double> map) {
    var entries = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }

  // --- UI HELPER FOR STAT ROWS ---
  Widget _buildStatRow(String title, double value, IconData icon, Color color) {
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
          Text(
            value.toStringAsFixed(1),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Map<String, double> currentData = _hoursByClass;
    if (_chartMode == 'Type') currentData = _hoursByType;
    if (_chartMode == 'Engine') currentData = _hoursByEngine;

    return Scaffold(
      appBar: AppBar(
        title: Text('$_logbookName Dashboard'),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAnalytics,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text("Flight Experience",
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),

                  // --- TOP SUMMARY CARDS ---
                  Row(
                    children: [
                      Expanded(
                          child: _buildStatCard(
                              "Total Hours",
                              _totalHours.toStringAsFixed(1),
                              Icons.schedule,
                              Colors.blueAccent)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _buildStatCard(
                              "PIC Hours",
                              _picHours.toStringAsFixed(1),
                              Icons.star,
                              Colors.orangeAccent)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _buildStatCard(
                              "Landings",
                              _totalLandings.toString(),
                              Icons.flight_land,
                              Colors.green)),
                    ],
                  ),

                  const SizedBox(height: 40),

                  // --- DYNAMIC CHART SECTION ---
                  if (_totalHours > 0) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Time Breakdown",
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                  _isPieChart
                                      ? Icons.bar_chart
                                      : Icons.pie_chart,
                                  color: Colors.blueAccent),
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
                                  icon: const Icon(Icons.arrow_drop_down,
                                      color: Colors.blueAccent),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'Type', child: Text('By Model')),
                                    DropdownMenuItem(
                                        value: 'Class',
                                        child: Text('By Class')),
                                    DropdownMenuItem(
                                        value: 'Engine',
                                        child: Text('By Engine')),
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

                    // --- DETAILED BREAKDOWNS ---
                    const Text("Command Time",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow("Pilot in Command (PIC)", _picHours,
                                Icons.person, Colors.green),
                            const Divider(),
                            _buildStatRow("Second in Command (SIC)", _sicHours,
                                Icons.person_outline, Colors.lightGreen),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                    const Text("Training & Instruction",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow("Dual Received", _dualReceived,
                                Icons.school, Colors.orange),
                            const Divider(),
                            _buildStatRow("Dual Given", _dualGiven,
                                Icons.history_edu, Colors.deepOrange),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                    const Text("Conditions",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildStatRow("Night Time", _nightHours,
                                Icons.nights_stay, Colors.indigoAccent),
                            const Divider(),
                            _buildStatRow("Actual Instrument", _actualInst,
                                Icons.cloud, Colors.grey),
                            const Divider(),
                            _buildStatRow("Simulated Instrument", _simInst,
                                Icons.visibility_off, Colors.blueGrey),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 40), // Bottom padding
                  ] else ...[
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 40.0),
                        child: Text("Log some flights to see your analytics!",
                            style: TextStyle(color: Colors.grey, fontSize: 16)),
                      ),
                    )
                  ]
                ],
              ),
            ),
    );
  }

  // --- UI HELPER WIDGETS ---

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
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
          Text(value,
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 4),
          Text(title,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildPieChartSections(
      Map<String, double> currentData) {
    if (currentData.isEmpty) return [];

    double totalTracked = currentData.values.fold(0, (sum, val) => sum + val);
    if (totalTracked == 0) totalTracked = 1;

    List<PieChartSectionData> sections = [];
    int colorIndex = 0;

    currentData.forEach((key, value) {
      if (value > 0) {
        Color sliceColor = _chartColors[colorIndex % _chartColors.length];
        double percentage = (value / totalTracked) * 100;

        String titleText =
            percentage > 4 ? '${percentage.toStringAsFixed(0)}%' : '';

        sections.add(PieChartSectionData(
          color: sliceColor,
          value: value,
          title: titleText,
          radius: 60,
          titleStyle: const TextStyle(
              fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
        ));
        colorIndex++;
      }
    });

    return sections;
  }

  Widget _buildBarChart(Map<String, double> currentData) {
    if (currentData.isEmpty) return const SizedBox.shrink();

    List<String> keys = currentData.keys.toList();
    List<BarChartGroupData> barGroups = [];
    int colorIndex = 0;

    for (int i = 0; i < keys.length; i++) {
      double value = currentData[keys[i]]!;
      if (value > 0) {
        barGroups.add(
          BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: value,
                color: _chartColors[colorIndex % _chartColors.length],
                width: 20,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(6)),
              )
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
                        child: Text(value.toInt().toString(),
                            style: const TextStyle(
                                fontSize: 10, color: Colors.grey)),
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
                    int index = value.toInt();
                    if (index >= 0 && index < keys.length) {
                      String text = keys[index];
                      if (text.length > 7) text = '${text.substring(0, 6)}..';
                      return Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(text,
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white70)),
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

  Widget _buildDynamicLegend(Map<String, double> currentData) {
    int colorIndex = 0;

    return Wrap(
      spacing: 16,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: currentData.entries.where((e) => e.value > 0).map((entry) {
        Color c = _chartColors[colorIndex % _chartColors.length];
        colorIndex++;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c)),
            const SizedBox(width: 6),
            Text("${entry.key} (${entry.value.toStringAsFixed(1)}h)",
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        );
      }).toList(),
    );
  }
}
