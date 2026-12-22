import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/flight_time.dart';
import '../core/frat_engine.dart';
import '../data/weather_api_service.dart';
import '../database/database_helper.dart';

typedef FratRow = Map<String, dynamic>;
typedef FratList = List<FratRow>;

class FratScreen extends StatefulWidget {
  const FratScreen({super.key});

  @override
  State<FratScreen> createState() => _FratScreenState();
}

class _FratScreenState extends State<FratScreen> {
  bool _isLoading = true;
  bool _isFetchingWx = false;

  FlightList _flights = [];
  List<String> _aircraftTypes = [];
  FratList _recentAssessments = [];
  String? _selectedAircraftType;

  PersonalMinimums _minimums = const PersonalMinimums();
  MetarMetrics? _fetchedMetar;

  final _destController = TextEditingController();
  final _mitigationsController = TextEditingController();

  bool _isIfrFlight = false;
  bool _isNightFlight = false;
  int _fatigueScore = 0;
  int _stressScore = 0;
  int _familiarityScore = 0;
  int _squawksScore = 0;
  int _airspaceScore = 0;
  int _pressureScore = 0;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _destController.dispose();
    _mitigationsController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final prefs = await SharedPreferences.getInstance();
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();
    final recent = await DatabaseHelper.instance.getRecentFratAssessments();

    final Set<String> types = {};
    for (final f in flights) {
      final t = f['aircraftType']?.toString().trim().toUpperCase() ?? '';
      if (t.isNotEmpty) types.add(t);
    }
    final sortedTypes = types.toList()..sort();

    final loadedMinimums = PersonalMinimums(
      minCeilingVfrFt: prefs.getInt('pm_ceil_vfr') ?? 3000,
      minCeilingIfrFt: prefs.getInt('pm_ceil_ifr') ?? 800,
      minVisibilityVfrSm: prefs.getDouble('pm_vis_vfr') ?? 5.0,
      minVisibilityIfrSm: prefs.getDouble('pm_vis_ifr') ?? 2.0,
      maxWindKt: prefs.getInt('pm_max_wind') ?? 20,
      maxGustKt: prefs.getInt('pm_max_gust') ?? 25,
      maxDaysSinceLastFlight: prefs.getInt('pm_max_days') ?? 30,
      minHoursLast90Days: prefs.getDouble('pm_min_90d_hrs') ?? 10.0,
    );

    if (!mounted) return;
    setState(() {
      _flights = flights;
      _aircraftTypes = sortedTypes;
      _selectedAircraftType = sortedTypes.isNotEmpty ? sortedTypes.first : null;
      _recentAssessments = recent;
      _minimums = loadedMinimums;
      _isLoading = false;
    });
  }

  Future<void> _fetchLiveDestinationMetar() async {
    final code = _destController.text.trim().toUpperCase();
    if (code.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a 3- or 4-letter airport code (e.g., TJSJ).'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isFetchingWx = true);
    try {
      final snap = await WeatherApiService.fetchStructuredSnapshot(
        code,
        DateTime.now().toUtc(),
      );
      if (!mounted) return;
      if (snap?.rawMetar != null && snap!.rawMetar!.isNotEmpty) {
        setState(() {
          _fetchedMetar = MetarMetrics.parse(snap.rawMetar!);
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No current METAR found for $code.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isFetchingWx = false);
    }
  }

  Future<void> _saveAssessment(FratResult result) async {
    await DatabaseHelper.instance.insertFratAssessment({
      'assessedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'destinationIcao': _destController.text.trim().toUpperCase(),
      'aircraftType': _selectedAircraftType ?? '',
      'pilotScore': result.pilotScore,
      'aircraftScore': result.aircraftScore,
      'environmentScore': result.environmentScore,
      'externalPressureScore': result.externalPressureScore,
      'totalScore': result.totalScore,
      'riskBand': result.riskBand,
      'rawMetar': _fetchedMetar?.rawMetar ?? '',
      'breachedMinimumsJson': jsonEncode(result.breachedMinimums),
      'mitigationsText': _mitigationsController.text.trim(),
    });

    final refreshed = await DatabaseHelper.instance.getRecentFratAssessments();
    if (!mounted) return;
    setState(() => _recentAssessments = refreshed);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Preflight assessment saved (${result.riskBand} • Score ${result.totalScore}).',
        ),
        backgroundColor: _bandColor(result.riskBand),
      ),
    );
  }

  Future<void> _showPersonalMinimumsDialog() async {
    final ceilVfrCtrl =
        TextEditingController(text: _minimums.minCeilingVfrFt.toString());
    final ceilIfrCtrl =
        TextEditingController(text: _minimums.minCeilingIfrFt.toString());
    final visVfrCtrl =
        TextEditingController(text: _minimums.minVisibilityVfrSm.toString());
    final visIfrCtrl =
        TextEditingController(text: _minimums.minVisibilityIfrSm.toString());
    final windCtrl =
        TextEditingController(text: _minimums.maxWindKt.toString());
    final gustCtrl =
        TextEditingController(text: _minimums.maxGustKt.toString());
    final daysCtrl = TextEditingController(
      text: _minimums.maxDaysSinceLastFlight.toString(),
    );
    final hrs90Ctrl =
        TextEditingController(text: _minimums.minHoursLast90Days.toString());

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Personal Minimums'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _minField(ceilVfrCtrl, 'Min VFR Ceiling (ft AGL)'),
              _minField(visVfrCtrl, 'Min VFR Visibility (SM)'),
              _minField(ceilIfrCtrl, 'Min IFR Ceiling (ft AGL)'),
              _minField(visIfrCtrl, 'Min IFR Visibility (SM)'),
              _minField(windCtrl, 'Max Sustained Wind (kt)'),
              _minField(gustCtrl, 'Max Wind Gust (kt)'),
              _minField(daysCtrl, 'Max Days Since Last Flight'),
              _minField(hrs90Ctrl, 'Min Hours in Last 90 Days'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save Minimums'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final updated = _minimums.copyWith(
        minCeilingVfrFt: int.tryParse(ceilVfrCtrl.text) ?? 3000,
        minCeilingIfrFt: int.tryParse(ceilIfrCtrl.text) ?? 800,
        minVisibilityVfrSm: double.tryParse(visVfrCtrl.text) ?? 5.0,
        minVisibilityIfrSm: double.tryParse(visIfrCtrl.text) ?? 2.0,
        maxWindKt: int.tryParse(windCtrl.text) ?? 20,
        maxGustKt: int.tryParse(gustCtrl.text) ?? 25,
        maxDaysSinceLastFlight: int.tryParse(daysCtrl.text) ?? 30,
        minHoursLast90Days: double.tryParse(hrs90Ctrl.text) ?? 10.0,
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('pm_ceil_vfr', updated.minCeilingVfrFt);
      await prefs.setInt('pm_ceil_ifr', updated.minCeilingIfrFt);
      await prefs.setDouble('pm_vis_vfr', updated.minVisibilityVfrSm);
      await prefs.setDouble('pm_vis_ifr', updated.minVisibilityIfrSm);
      await prefs.setInt('pm_max_wind', updated.maxWindKt);
      await prefs.setInt('pm_max_gust', updated.maxGustKt);
      await prefs.setInt('pm_max_days', updated.maxDaysSinceLastFlight);
      await prefs.setDouble('pm_min_90d_hrs', updated.minHoursLast90Days);

      if (mounted) setState(() => _minimums = updated);
    }

    ceilVfrCtrl.dispose();
    ceilIfrCtrl.dispose();
    visVfrCtrl.dispose();
    visIfrCtrl.dispose();
    windCtrl.dispose();
    gustCtrl.dispose();
    daysCtrl.dispose();
    hrs90Ctrl.dispose();
  }

  Widget _minField(TextEditingController ctrl, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  Color _bandColor(String band) {
    switch (band) {
      case 'RED':
        return Colors.redAccent;
      case 'YELLOW':
        return Colors.orangeAccent;
      default:
        return Colors.green;
    }
  }

  Widget _buildScoreSelector({
    required String title,
    required int currentValue,
    required List<int> values,
    required List<String> labels,
    required ValueChanged<int> onSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: List.generate(values.length, (i) {
              final selected = currentValue == values[i];
              return ChoiceChip(
                label: Text('${labels[i]} (+${values[i]})'),
                selected: selected,
                selectedColor: Colors.blueAccent.withValues(alpha: 0.35),
                onSelected: (_) => onSelected(values[i]),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreChip(String label, int score) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $score',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final proficiency = FratEngine.computeProficiency(
      _flights,
      aircraftType: _selectedAircraftType,
    );
    final result = FratEngine.evaluate(
      FratInput(
        isIfrFlight: _isIfrFlight,
        isNightFlight: _isNightFlight,
        pilotFatigueScore: _fatigueScore,
        pilotStressScore: _stressScore,
        aircraftFamiliarityScore: _familiarityScore,
        aircraftSquawksScore: _squawksScore,
        airspaceTerrainScore: _airspaceScore,
        externalPressureScore: _pressureScore,
        proficiency: proficiency,
        metarMetrics: _fetchedMetar,
        personalMinimums: _minimums,
      ),
    );

    final bandColor = _bandColor(result.riskBand);
    final hrs90 =
        FlightTime.formatTotalDecimal([proficiency.minutesLast90Days]);
    final hrsType =
        FlightTime.formatTotalDecimal([proficiency.minutesInTypeLast90Days]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Preflight Risk Check (PAVE)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune, color: Colors.blueAccent),
            tooltip: 'Edit Personal Minimums',
            onPressed: _showPersonalMinimumsDialog,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- LIVE SCORE BANNER ---
          Card(
            color: bandColor.withValues(alpha: 0.14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: bandColor, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'RISK LEVEL: ${result.riskBand}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: bandColor,
                        ),
                      ),
                      Text(
                        'Score: ${result.totalScore}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: bandColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    result.guidance,
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _buildScoreChip('P', result.pilotScore),
                      _buildScoreChip('A', result.aircraftScore),
                      _buildScoreChip('V', result.environmentScore),
                      _buildScoreChip('E', result.externalPressureScore),
                    ],
                  ),
                  if (result.breachedMinimums.isNotEmpty) ...[
                    const Divider(height: 20),
                    const Text(
                      'Personal Minimums Breached:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...result.breachedMinimums.map(
                      (b) => Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '• $b',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.redAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // --- AUTO-PREFILLED LOGBOOK PROFICIENCY ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Auto-Filled From Your Logbook',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Last Flight: ${proficiency.daysSinceLastFlight != null ? "${proficiency.daysSinceLastFlight} days ago" : "No flights logged"}  •  90-Day Total: $hrs90 hrs',
                    style: const TextStyle(fontSize: 13),
                  ),
                  if (_aircraftTypes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Aircraft Type for This Flight',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      initialValue: _selectedAircraftType,
                      items: _aircraftTypes
                          .map(
                            (t) => DropdownMenuItem(value: t, child: Text(t)),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _selectedAircraftType = val),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '90-Day Hours in ${_selectedAircraftType ?? "Type"}: $hrsType hrs  •  Night Landings (90d): ${proficiency.nightLandingsLast90Days}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                  if (result.autoFactors.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...result.autoFactors.map(
                      (f) => Text(
                        '• $f',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.amberAccent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // --- LIVE DESTINATION WEATHER CHECK ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Live Destination Weather Check',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _destController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Airport ICAO (e.g., TJSJ)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed:
                            _isFetchingWx ? null : _fetchLiveDestinationMetar,
                        icon: _isFetchingWx
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_download, size: 18),
                        label: const Text('Check WX'),
                      ),
                    ],
                  ),
                  if (_fetchedMetar != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Category: ${_fetchedMetar!.flightCategory ?? "Unknown"} • '
                            'Ceil: ${_fetchedMetar!.ceilingFt != null ? "${_fetchedMetar!.ceilingFt} ft" : "Clear/Unl"} • '
                            'Vis: ${_fetchedMetar!.visibilitySm != null ? "${_fetchedMetar!.visibilitySm} SM" : "N/A"}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: Colors.lightBlueAccent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _fetchedMetar!.rawMetar,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // --- PAVE ASSESSMENT CONTROLS ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PAVE Preflight Factors',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('IFR Flight'),
                          value: _isIfrFlight,
                          onChanged: (v) => setState(() => _isIfrFlight = v),
                        ),
                      ),
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Night'),
                          value: _isNightFlight,
                          onChanged: (v) => setState(() => _isNightFlight = v),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  _buildScoreSelector(
                    title: 'Pilot — Rest & Fatigue',
                    currentValue: _fatigueScore,
                    values: const [0, 2, 5],
                    labels: const ['Well Rested', 'Mildly Tired', 'Fatigued'],
                    onSelected: (v) => setState(() => _fatigueScore = v),
                  ),
                  _buildScoreSelector(
                    title: 'Pilot — Stress & Health (IMSAFE)',
                    currentValue: _stressScore,
                    values: const [0, 2, 5],
                    labels: const ['100% Fit', 'Mild Stress', 'High Stress'],
                    onSelected: (v) => setState(() => _stressScore = v),
                  ),
                  _buildScoreSelector(
                    title: 'Aircraft — Familiarity & Avionics',
                    currentValue: _familiarityScore,
                    values: const [0, 2, 4],
                    labels: const ['Very Familiar', 'Moderate', 'New/Complex'],
                    onSelected: (v) => setState(() => _familiarityScore = v),
                  ),
                  _buildScoreSelector(
                    title: 'Aircraft — Squawks / Maintenance',
                    currentValue: _squawksScore,
                    values: const [0, 2, 5],
                    labels: const ['None', 'Minor Deferred', 'Unresolved'],
                    onSelected: (v) => setState(() => _squawksScore = v),
                  ),
                  _buildScoreSelector(
                    title: 'Environment — Airspace & Terrain',
                    currentValue: _airspaceScore,
                    values: const [0, 2, 5],
                    labels: const ['Familiar', 'Busy / New', 'Mountain / High'],
                    onSelected: (v) => setState(() => _airspaceScore = v),
                  ),
                  _buildScoreSelector(
                    title: 'External Pressures — Schedule / Passengers',
                    currentValue: _pressureScore,
                    values: const [0, 2, 5],
                    labels: const ['Flexible', 'Mild Deadline', 'Must-Make'],
                    onSelected: (v) => setState(() => _pressureScore = v),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          TextField(
            controller: _mitigationsController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Risk Mitigations & Go/No-Go Notes',
              hintText:
                  'e.g., Added 1 hr reserve fuel, filed alternate TJBQ, departing before sunset...',
              border: OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 12),

          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: bandColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
            onPressed: () => _saveAssessment(result),
            icon: const Icon(Icons.shield),
            label: const Text(
              'Save Preflight Risk Check',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),

          const SizedBox(height: 8),
          const Text(
            'Note: This assessment supports—and never replaces—Pilot in Command judgment under 14 CFR § 91.3.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),

          if (_recentAssessments.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text(
              'Recent Preflight Checks',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 8),
            ..._recentAssessments.take(5).map((row) {
              final band = row['riskBand']?.toString() ?? 'GREEN';
              final c = _bandColor(band);
              final ts =
                  DateTime.tryParse(row['assessedAtUtc']?.toString() ?? '');
              final dateText = ts != null
                  ? DateFormat('MMM d, HH:mm').format(ts.toLocal())
                  : '';
              final dest = (row['destinationIcao']?.toString() ?? '').isEmpty
                  ? 'Local'
                  : row['destinationIcao'].toString();
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: Icon(Icons.shield, color: c),
                  title: Text(
                    '$dest • Score ${row['totalScore']} ($band)',
                    style: TextStyle(fontWeight: FontWeight.bold, color: c),
                  ),
                  subtitle: Text(
                    '$dateText${(row['mitigationsText']?.toString() ?? '').isNotEmpty ? ' • ${row['mitigationsText']}' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 36),
        ],
      ),
    );
  }
}
