import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../core/flight_time.dart';
import '../database/database_helper.dart';
import 'add_flight_screen.dart';

typedef FlightRow = Map<String, dynamic>;
typedef SnapshotList = List<FlightRow>;

class FlightDetailScreen extends StatefulWidget {
  final FlightRow flight;

  const FlightDetailScreen({super.key, required this.flight});

  @override
  State<FlightDetailScreen> createState() => _FlightDetailScreenState();
}

class _FlightDetailScreenState extends State<FlightDetailScreen> {
  SnapshotList _weatherSnapshots = [];
  late TextEditingController _diaryController;
  bool _savingDiary = false;

  @override
  void initState() {
    super.initState();
    _diaryController = TextEditingController(
      text: widget.flight['diaryReflection']?.toString() ?? '',
    );
    _loadWeatherSnapshots();
  }

  @override
  void dispose() {
    _diaryController.dispose();
    super.dispose();
  }

  Future<void> _loadWeatherSnapshots() async {
    final flightId = int.tryParse(widget.flight['id']?.toString() ?? '');
    if (flightId == null) return;
    final snaps =
        await DatabaseHelper.instance.getWeatherSnapshotsForFlight(flightId);
    if (!mounted) return;
    setState(() => _weatherSnapshots = snaps);
  }

  Future<void> _saveDiaryNote() async {
    final flightId = int.tryParse(widget.flight['id']?.toString() ?? '');
    if (flightId == null || _savingDiary) return;

    setState(() => _savingDiary = true);
    try {
      await DatabaseHelper.instance.updateDiaryReflection(
        flightId,
        _diaryController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Diary debrief saved!'),
          backgroundColor: Colors.green,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingDiary = false);
    }
  }

  int _mins(String minKey, String legacyKey) {
    final f = widget.flight;
    if (f[minKey] != null) return int.tryParse(f[minKey].toString()) ?? 0;
    return FlightTime.parseToMinutes(f[legacyKey]);
  }

  String _fmtHours(int minutes) {
    final dec = FlightTime.formatTotalDecimal([minutes]);
    final hm = FlightTime.formatHHMM(minutes);
    return minutes > 0 ? '$dec hrs ($hm)' : '0.0 hrs';
  }

  Color _wxCategoryColor(String? cat) {
    switch (cat?.toUpperCase()) {
      case 'VFR':
        return Colors.green;
      case 'MVFR':
        return Colors.blueAccent;
      case 'IFR':
        return Colors.redAccent;
      case 'LIFR':
        return Colors.purpleAccent;
      default:
        return Colors.grey;
    }
  }

  List<dynamic> _parseAuditWarnings() {
    final raw = widget.flight['auditWarningsJson']?.toString().trim() ?? '';
    if (raw.isEmpty || raw == '[]') return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {}
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final flight = widget.flight;

    Widget buildDetailRow(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 15),
            ),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget buildSectionTitle(String title) {
      return Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8, left: 4),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Colors.blueAccent,
          ),
        ),
      );
    }

    final dep = flight['departure']?.toString().trim() ?? '';
    final arr = flight['arrival']?.toString().trim() ?? '';
    final tail = flight['aircraftId']?.toString().trim() ?? 'N/A';
    final acType = flight['aircraftType']?.toString().trim() ?? 'N/A';
    final rawRoute = flight['route']?.toString().trim() ?? '';
    final routeDisplay = rawRoute.isEmpty ? 'Direct' : rawRoute;
    final dateDisplay = (flight['date']?.toString() ?? '').split('T').first;

    final totalMin = _mins('totalTimeMin', 'totalTime');
    final picMin = _mins('picMin', 'pic');
    final sicMin = _mins('sicMin', 'sic');
    final xcMin = _mins('xcAllMin', 'crossCountry');
    final nightMin = _mins('nightMin', 'night');
    final dualRcvdMin = _mins('dualReceivedMin', 'dualReceived');
    final dualGivenMin = _mins('dualGivenMin', 'dualGiven');
    final simMin = _mins('simulatorMin', 'simulator');
    final actualInstMin = _mins('actualInstMin', 'actualInstrument');
    final simInstMin = _mins('simInstMin', 'simulatedInstrument');
    final dutyMin = _mins('totalDutyMin', 'totalDuty');

    final blockOut = flight['blockOut']?.toString().trim() ?? '';
    final blockIn = flight['blockIn']?.toString().trim() ?? '';

    final approaches = [
      flight['approach1'],
      flight['approach2'],
      flight['approach3'],
    ]
        .where((a) => a != null && a.toString().trim().isNotEmpty)
        .map((a) => a.toString().trim())
        .join(', ');

    final instructorName = flight['instructorName']?.toString().trim() ?? '';
    final instructorCert =
        flight['instructorCertificate']?.toString().trim() ?? '';
    final sigPath = flight['instructorSignaturePath']?.toString().trim() ?? '';
    final hasSigFile = sigPath.isNotEmpty && File(sigPath).existsSync();
    final showTrainingSection = dualRcvdMin > 0 ||
        dualGivenMin > 0 ||
        instructorName.isNotEmpty ||
        sigPath.isNotEmpty;

    final auditWarnings = _parseAuditWarnings();

    return Scaffold(
      appBar: AppBar(
        title: Text('$dep ➔ $arr'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.blueAccent),
            tooltip: 'Edit Flight',
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddFlightScreen(existingFlight: flight),
                ),
              );
              if (result == true && context.mounted) {
                Navigator.pop(context, true);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.redAccent),
            tooltip: 'Delete Flight',
            onPressed: () async {
              final confirm = await showDialog<bool>(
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

              if (confirm == true) {
                await DatabaseHelper.instance.deleteFlight(flight['id']);
                if (context.mounted) Navigator.pop(context, true);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text(
                dateDisplay,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (auditWarnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: Colors.amber.withValues(alpha: 0.14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Colors.amberAccent),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.amberAccent,
                            size: 18,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Needs Review (Audit Check)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.amberAccent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...auditWarnings.map((w) {
                        final msg =
                            (w is Map ? w['message'] : w)?.toString() ?? '';
                        return Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '• $msg',
                            style: const TextStyle(fontSize: 12),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
            const Divider(height: 28),
            buildSectionTitle('Aircraft & Route'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow('Tail Number', tail),
                    buildDetailRow('Type', acType),
                    buildDetailRow('Route', routeDisplay),
                    buildDetailRow('Distance', "${flight['distance'] ?? 0} nm"),
                    if (blockOut.isNotEmpty || blockIn.isNotEmpty)
                      buildDetailRow(
                        'Block (Out / In)',
                        "${blockOut.isEmpty ? '--:--' : '${blockOut}Z'} / ${blockIn.isEmpty ? '--:--' : '${blockIn}Z'}",
                      ),
                  ],
                ),
              ),
            ),
            buildSectionTitle('Experience'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow('Total Time', _fmtHours(totalMin)),
                    buildDetailRow('PIC', _fmtHours(picMin)),
                    if (sicMin > 0) buildDetailRow('SIC', _fmtHours(sicMin)),
                    buildDetailRow('Cross Country', _fmtHours(xcMin)),
                    buildDetailRow('Night', _fmtHours(nightMin)),
                    if (simMin > 0)
                      buildDetailRow(
                        "Simulator (${flight['simulatorType'] ?? 'SIM'})",
                        _fmtHours(simMin),
                      ),
                  ],
                ),
              ),
            ),
            if (showTrainingSection) ...[
              buildSectionTitle('Training & Sign-Off'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (dualRcvdMin > 0)
                        buildDetailRow(
                          'Dual Received',
                          _fmtHours(dualRcvdMin),
                        ),
                      if (dualGivenMin > 0)
                        buildDetailRow('Dual Given', _fmtHours(dualGivenMin)),
                      if (instructorName.isNotEmpty)
                        buildDetailRow('Instructor', instructorName),
                      if (instructorCert.isNotEmpty)
                        buildDetailRow('CFI Certificate', instructorCert),
                      if (hasSigFile) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Instructor Signature',
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 90,
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Image.file(
                            File(sigPath),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ] else if (sigPath.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Signed on original device (signature file not synced locally).',
                          style: TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            buildSectionTitle('IFR & Currency'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow('Actual Inst.', _fmtHours(actualInstMin)),
                    buildDetailRow('Simulated Inst.', _fmtHours(simInstMin)),
                    buildDetailRow(
                      'Approaches',
                      approaches.isEmpty ? 'None' : approaches,
                    ),
                    buildDetailRow('Holds', "${flight['holds'] ?? 0}"),
                    buildDetailRow(
                      'Landings (Day/Night)',
                      "${flight['dayLandings'] ?? 0} / ${flight['nightLandings'] ?? 0}",
                    ),
                  ],
                ),
              ),
            ),
            if (_weatherSnapshots.isNotEmpty) ...[
              buildSectionTitle('Archived Flight Weather'),
              ..._weatherSnapshots.map((snap) {
                final cat = snap['flightCategory']?.toString();
                final catColor = _wxCategoryColor(cat);
                final rawMetar = snap['rawMetar']?.toString() ?? '';
                final rawTaf = snap['rawTaf']?.toString() ?? '';
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "${snap['phase']} • ${snap['stationIcao']}",
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (cat != null && cat.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: catColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: catColor),
                                ),
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    color: catColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (rawMetar.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            rawMetar,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                        if (rawTaf.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'TAF: $rawTaf',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            ],
            buildSectionTitle('Duty Status'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow(
                      'Flight Rule',
                      flight['flightRule']?.toString() ?? 'Part 91',
                    ),
                    buildDetailRow('Total Duty', _fmtHours(dutyMin)),
                  ],
                ),
              ),
            ),
            buildSectionTitle('Logbook Remarks'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    flight['remarks'] != null &&
                            flight['remarks'].toString().isNotEmpty
                        ? flight['remarks'].toString()
                        : 'No remarks.',
                    style: const TextStyle(
                      fontSize: 15,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ),
            ),
            buildSectionTitle('Pilot Diary & Debrief'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _diaryController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText:
                            'What went well? Approach lessons, crosswind notes, or personal memories (kept separate from official remarks)...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        onPressed: _savingDiary ? null : _saveDiaryNote,
                        icon: _savingDiary
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.book_outlined, size: 18),
                        label: const Text('Save Debrief'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
