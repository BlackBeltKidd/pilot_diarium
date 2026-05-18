import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import 'add_flight_screen.dart'; // REQUIRED to know where to navigate

class FlightDetailScreen extends StatelessWidget {
  final Map<String, dynamic> flight;

  const FlightDetailScreen({super.key, required this.flight});

  @override
  Widget build(BuildContext context) {
    Widget buildDetailRow(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.grey, fontSize: 16)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
      );
    }

    Widget buildSectionTitle(String title) {
      return Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8, left: 4),
        child: Text(
          title, 
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blueAccent)
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${flight['departure']} ➔ ${flight['arrival']}'),
        actions: [
          // THE FIX: The navigation command is safely inside a button!
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.blueAccent),
            tooltip: "Edit Flight",
            onPressed: () async {
              final result = await Navigator.push(context, MaterialPageRoute(
                builder: (context) => AddFlightScreen(existingFlight: flight)
              ));
              if (result == true && context.mounted) {
                Navigator.pop(context, true); 
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.redAccent),
            tooltip: "Delete Flight",
            onPressed: () async {
              bool? confirm = await showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Delete Flight?'),
                  content: const Text('Are you sure? This cannot be undone.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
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
              child: Text(flight['date'].toString().split('T')[0], style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 30),

            buildSectionTitle("Aircraft & Route"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow("Tail Number", flight['aircraftId']),
                    buildDetailRow("Type", flight['aircraftType']),
                    buildDetailRow("Route", flight['route'] ?? "Direct"),
                    buildDetailRow("Distance", "${flight['distance'] ?? 0} nm"),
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
                    buildDetailRow("Total Time", "${flight['totalTime']} hrs"),
                    buildDetailRow("PIC", "${flight['pic']} hrs"),
                    buildDetailRow("Cross Country", "${flight['crossCountry'] ?? 0.0} hrs"),
                    buildDetailRow("Night", "${flight['night'] ?? 0.0} hrs"),
                  ],
                ),
              ),
            ),

            buildSectionTitle("IFR & Currency"),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    buildDetailRow("Actual Inst.", "${flight['actualInstrument'] ?? 0.0} hrs"),
                    buildDetailRow("Simulated Inst.", "${flight['simulatedInstrument'] ?? 0.0} hrs"),
                    buildDetailRow("Approaches", "${flight['approach1']}, ${flight['approach2']}".replaceAll(RegExp(r',\s*$'), '')),
                    buildDetailRow("Holds", "${flight['holds'] ?? 0}"),
                    buildDetailRow("Landings (Day/Night)", "${flight['dayLandings'] ?? 0} / ${flight['nightLandings'] ?? 0}"),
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
                    buildDetailRow("Flight Rule", flight['flightRule'] ?? "Part 91"),
                    buildDetailRow("Total Duty", "${flight['totalDuty'] ?? 0.0} hrs"),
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
                    flight['remarks'] != null && flight['remarks'].toString().isNotEmpty ? flight['remarks'] : "No remarks.",
                    style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic),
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