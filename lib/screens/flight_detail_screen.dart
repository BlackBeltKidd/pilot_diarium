import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../database/database_helper.dart';
import 'add_flight_screen.dart';

class FlightDetailScreen extends StatelessWidget {
  final Map<String, dynamic> flight;

  const FlightDetailScreen({super.key, required this.flight});

  double _numVal(dynamic val) => double.tryParse(val?.toString() ?? '0') ?? 0.0;

  @override
  Widget build(BuildContext context) {
    Widget buildDetailRow(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 16),
            ),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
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
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.blueAccent,
          ),
        ),
      );
    }

    final String dep = flight['departure']?.toString().trim() ?? '';
    final String arr = flight['arrival']?.toString().trim() ?? '';
    final String tail = flight['aircraftId']?.toString().trim() ?? 'N/A';
    final String acType = flight['aircraftType']?.toString().trim() ?? 'N/A';
    final String rawRoute = flight['route']?.toString().trim() ?? '';
    final String routeDisplay = rawRoute.isEmpty ? 'Direct' : rawRoute;
    final String dateDisplay =
        (flight['date']?.toString() ?? '').split('T').first;

    final double totalTime = _numVal(flight['totalTime']);
    final double pic = _numVal(flight['pic']);
    final double sic = _numVal(flight['sic']);
    final double xc = _numVal(flight['crossCountry']);
    final double night = _numVal(flight['night']);
    final double dualReceived = _numVal(flight['dualReceived']);
    final double dualGiven = _numVal(flight['dualGiven']);
    final double simulator = _numVal(flight['simulator']);
    final double actualInst = _numVal(flight['actualInstrument']);
    final double simInst = _numVal(flight['simulatedInstrument']);
    final double totalDuty = _numVal(flight['totalDuty']);

    final String blockOut = flight['blockOut']?.toString().trim() ?? '';
    final String blockIn = flight['blockIn']?.toString().trim() ?? '';

    final String approaches = [
      flight['approach1'],
      flight['approach2'],
      flight['approach3'],
    ]
        .where((a) => a != null && a.toString().trim().isNotEmpty)
        .map((a) => a.toString().trim())
        .join(', ');

    final String instructorName =
        flight['instructorName']?.toString().trim() ?? '';
    final String instructorCert =
        flight['instructorCertificate']?.toString().trim() ?? '';
    final String sigPath =
        flight['instructorSignaturePath']?.toString().trim() ?? '';
    final bool hasSigFile = sigPath.isNotEmpty && File(sigPath).existsSync();
    final bool showTrainingSection = dualReceived > 0 ||
        dualGiven > 0 ||
        instructorName.isNotEmpty ||
        sigPath.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text('$dep ➔ $arr'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.blueAccent),
            tooltip: "Edit Flight",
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
            tooltip: "Delete Flight",
            onPressed: () async {
              bool? confirm = await showDialog<bool>(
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
            const Divider(height: 30),
            buildSectionTitle("Aircraft & Route"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow("Tail Number", tail),
                    buildDetailRow("Type", acType),
                    buildDetailRow("Route", routeDisplay),
                    buildDetailRow("Distance", "${flight['distance'] ?? 0} nm"),
                    if (blockOut.isNotEmpty || blockIn.isNotEmpty)
                      buildDetailRow(
                        "Block (Out / In)",
                        "${blockOut.isEmpty ? '--:--' : '${blockOut}Z'} / ${blockIn.isEmpty ? '--:--' : '${blockIn}Z'}",
                      ),
                  ],
                ),
              ),
            ),
            buildSectionTitle("Experience"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow("Total Time", "$totalTime hrs"),
                    buildDetailRow("PIC", "$pic hrs"),
                    if (sic > 0) buildDetailRow("SIC", "$sic hrs"),
                    buildDetailRow("Cross Country", "$xc hrs"),
                    buildDetailRow("Night", "$night hrs"),
                    if (simulator > 0)
                      buildDetailRow(
                        "Simulator (${flight['simulatorType'] ?? 'SIM'})",
                        "$simulator hrs",
                      ),
                  ],
                ),
              ),
            ),
            if (showTrainingSection) ...[
              buildSectionTitle("Training & Sign-Off"),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (dualReceived > 0)
                        buildDetailRow("Dual Received", "$dualReceived hrs"),
                      if (dualGiven > 0)
                        buildDetailRow("Dual Given", "$dualGiven hrs"),
                      if (instructorName.isNotEmpty)
                        buildDetailRow("Instructor", instructorName),
                      if (instructorCert.isNotEmpty)
                        buildDetailRow("CFI Certificate", instructorCert),
                      if (hasSigFile) ...[
                        const SizedBox(height: 12),
                        const Text(
                          "Instructor Signature",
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
                          "Signed on original device (signature file not synced locally).",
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
            buildSectionTitle("IFR & Currency"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow("Actual Inst.", "$actualInst hrs"),
                    buildDetailRow("Simulated Inst.", "$simInst hrs"),
                    buildDetailRow(
                      "Approaches",
                      approaches.isEmpty ? "None" : approaches,
                    ),
                    buildDetailRow("Holds", "${flight['holds'] ?? 0}"),
                    buildDetailRow(
                      "Landings (Day/Night)",
                      "${flight['dayLandings'] ?? 0} / ${flight['nightLandings'] ?? 0}",
                    ),
                  ],
                ),
              ),
            ),
            buildSectionTitle("Duty Status"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow(
                      "Flight Rule",
                      flight['flightRule']?.toString() ?? "Part 91",
                    ),
                    buildDetailRow("Total Duty", "$totalDuty hrs"),
                  ],
                ),
              ),
            ),
            buildSectionTitle("Remarks"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    flight['remarks'] != null &&
                            flight['remarks'].toString().isNotEmpty
                        ? flight['remarks'].toString()
                        : "No remarks.",
                    style: const TextStyle(
                      fontSize: 16,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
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
