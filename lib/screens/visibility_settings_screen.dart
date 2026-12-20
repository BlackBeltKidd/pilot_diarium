import 'package:material_ui/material_ui.dart';
import '../managers/visibility_manager.dart';

class VisibilitySettingsScreen extends StatefulWidget {
  const VisibilitySettingsScreen({super.key});

  @override
  State<VisibilitySettingsScreen> createState() =>
      _VisibilitySettingsScreenState();
}

class _VisibilitySettingsScreenState extends State<VisibilitySettingsScreen> {
  List<String> _visibleFields = [];
  bool _isLoading = true;

  // A master dictionary of all the fields your database tracks
  final Map<String, Map<String, String>> _allAvailableFields = {
    'Times & Engine': {
      'blockTimes': 'Block Out / Block In',
      'hobbs': 'Hobbs Start/End',
      'tach': 'Tach Start/End',
      'totalTime': 'Total Time',
      'pic': 'PIC (Pilot in Command)',
      'sic': 'SIC (Second in Command)',
      'night': 'Night Time',
      'crossCountry': 'Cross Country',
      'nightXc': 'Night XC',
    },
    'Training & Instructing': {
      'dualReceived': 'Dual Received',
      'dualGiven': 'Dual Given',
      'solo': 'Solo',
      'instructorDetails': 'Instructor Name & Details',
    },
    'Instrument / IFR': {
      'actualInstrument': 'Actual Instrument',
      'simulatedInstrument': 'Simulated / Hood',
      'simulator': 'Flight Simulator (FTD)',
      'approachDetails': 'Approaches & Holds',
      'flightRule': 'Flight Rules (VFR/IFR)',
    },
    'Operations': {
      'takeoffsLandings': 'Takeoffs & Landings',
      'distance': 'Distance Flown',
      'totalDuty': 'Total Duty Time',
      'remarks': 'Remarks & Comments',
    }
  };

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final fields = await VisibilityManager.getVisibleFields();
    setState(() {
      _visibleFields = fields;
      _isLoading = false;
    });
  }

  void _toggleField(String key, bool isVisible) async {
    setState(() {
      if (isVisible) {
        _visibleFields.add(key);
      } else {
        _visibleFields.remove(key);
      }
    });
    await VisibilityManager.setFieldVisibility(key, isVisible);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Customize Logbook Fields")),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              physics: const ClampingScrollPhysics(),
              children: _allAvailableFields.entries.map((category) {
                return ExpansionTile(
                  title: Text(category.key,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  initiallyExpanded: true,
                  children: category.value.entries.map((field) {
                    final key = field.key;
                    final title = field.value;
                    return SwitchListTile(
                      title: Text(title),
                      value: _visibleFields.contains(key),
                      onChanged: (bool value) => _toggleField(key, value),
                    );
                  }).toList(),
                );
              }).toList(),
            ),
    );
  }
}
