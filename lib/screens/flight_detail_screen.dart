import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../core/flight_time.dart';
import '../database/database_helper.dart';
import '../importers/track_log_parser.dart';
import 'add_flight_screen.dart';
import 'track_replay_screen.dart';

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
  FlightRow? _trackRow;
  late TextEditingController _diaryController;
  bool _savingDiary = false;
  bool _importingTrack = false;

  @override
  void initState() {
    super.initState();
    _diaryController = TextEditingController(
      text: widget.flight['diaryReflection']?.toString() ?? '',
    );
    _loadExtras();
  }

  @override
  void dispose() {
    _diaryController.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    final flightId = int.tryParse(widget.flight['id']?.toString() ?? '');
    if (flightId == null) return;
    final snaps =
        await DatabaseHelper.instance.getWeatherSnapshotsForFlight(flightId);
    final track = await DatabaseHelper.instance.getFlightTrack(flightId);
    if (!mounted) return;
    setState(() {
      _weatherSnapshots = snaps;
      _trackRow = track;
    });
  }

  Future<void> _importAndAttachTrack() async {
    final flightId = int.tryParse(widget.flight['id']?.toString() ?? '');
    if (flightId == null || _importingTrack) return;

    setState(() => _importingTrack = true);
    try {
      final PlatformFile? picked = await FilePicker.pickFile(
        type: FileType.any,
      );
      if (picked == null || picked.path == null) return;

      final rawText = await File(picked.path!).readAsString();
      final parsed = TrackLogParser.parse(rawText, fileName: picked.name);

      if (parsed.points.length < 2) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No valid GPS track points found. Supported: G1000 CSV, ForeFlight CSV, GPX, KML.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final record = <String, dynamic>{
        'flightId': flightId,
        'sourceFormat': parsed.format.label,
        'fileName': picked.name,
        'pointCount': parsed.points.length,
        'distanceNm': parsed.totalDistanceNm,
        'maxAltitudeFt': parsed.maxAltitudeFt,
        'maxSpeedKt': parsed.maxGroundSpeedKt,
        'durationMin': parsed.durationMin,
        'warningNote': parsed.warningNote,
        'pointsJson': parsed.encodePointsJson(maxPoints: 500),
        'importedAtUtc': DateTime.now().toUtc().toIso8601String(),
      };

      await DatabaseHelper.instance.saveFlightTrack(record);
      await _loadExtras();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Attached ${parsed.format.label} (${parsed.points.length} pts, ${parsed.totalDistanceNm.toStringAsFixed(1)} NM).',
          ),
          backgroundColor: Colors.green,
        ),
      );
      _openTrackReplay();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to import track: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _importingTrack = false);
    }
  }

  void _openTrackReplay() {
    final row = _trackRow;
    if (row == null) return;

    final dep = widget.flight['departure']?.toString().trim() ?? '';
    final arr = widget.flight['arrival']?.toString().trim() ?? '';
    final points = ParsedFlightTrack.decodePointsJson(
      row['pointsJson']?.toString() ?? '[]',
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TrackReplayScreen(
          title: '$dep ➔ $arr',
          sourceFormat: row['sourceFormat']?.toString() ?? 'Flight Track',
          distanceNm: (row['distanceNm'] as num?)?.toDouble() ?? 0.0,
          maxAltitudeFt: (row['maxAltitudeFt'] as num?)?.toDouble() ?? 0.0,
          maxSpeedKt: (row['maxSpeedKt'] as num?)?.toDouble() ?? 0.0,
          durationMin: (row['durationMin'] as num?)?.toInt() ?? 0,
          warningNote: row['warningNote']?.toString(),
          points: points,
        ),
      ),
    );
  }

  Future<void> _removeAttachedTrack() async {
    final flightId = int.tryParse(widget.flight['id']?.toString() ?? '');
    if (flightId == null) return;
    await DatabaseHelper.instance.deleteFlightTrack(flightId);
    if (!mounted) return;
    setState(() => _trackRow = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Flight track removed.')),
    );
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
            buildSectionTitle('Flight Track & Replay'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: _trackRow == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Attach a Garmin G1000/G3X CSV, ForeFlight CSV, GPX, or KML file to replay your route and altitude profile offline.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed:
                                _importingTrack ? null : _importAndAttachTrack,
                            icon: _importingTrack
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.route),
                            label: const Text(
                              'Import Track Log (G1000 / GPX / KML)',
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.alt_route,
                                color: Colors.cyanAccent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  "${_trackRow!['sourceFormat']} • ${((_trackRow!['distanceNm'] as num?) ?? 0).toStringAsFixed(1)} NM • Max ${((_trackRow!['maxAltitudeFt'] as num?) ?? 0).round()} ft",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: ElevatedButton.icon(
                                  onPressed: _openTrackReplay,
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Replay Track'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blueAccent,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Replace Track',
                                icon: const Icon(
                                  Icons.upload_file,
                                  color: Colors.white70,
                                ),
                                onPressed: _importingTrack
                                    ? null
                                    : _importAndAttachTrack,
                              ),
                              IconButton(
                                tooltip: 'Remove Track',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.redAccent,
                                ),
                                onPressed: _removeAttachedTrack,
                              ),
                            ],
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
