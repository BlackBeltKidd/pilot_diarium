import 'package:shared_preferences/shared_preferences.dart';

class VisibilityManager {
  static const String _prefKey = "visible_logbook_fields";

  // The default fields every pilot wants to see on day 1
  static const List<String> defaultFields = [
    'date',
    'aircraftId',
    'aircraftType',
    'departure',
    'arrival',
    'distance',
    'totalTime',
    'pic',
    'crossCountry',
    'actualInstrument',
    'approachDetails',
    'takeoffsLandings',
    'dayLandings',
    'nightLandings',
    'remarks'
  ];

  // Load the user's saved preferences
  static Future<List<String>> getVisibleFields() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? savedFields = prefs.getStringList(_prefKey);

    // THE FIX: Adding .toList() forces it to be unlocked and editable!
    return (savedFields ?? defaultFields).toList();
  }

  // Save a toggle change
  static Future<void> setFieldVisibility(
      String fieldName, bool isVisible) async {
    final prefs = await SharedPreferences.getInstance();

    // FIX: Adding .toList() ensures the list is mutable/unlocked!
    List<String> visibleFields =
        (prefs.getStringList(_prefKey) ?? defaultFields).toList();

    if (isVisible) {
      if (!visibleFields.contains(fieldName)) {
        visibleFields.add(fieldName);
      }
    } else {
      visibleFields.remove(fieldName);
    }

    await prefs.setStringList(_prefKey, visibleFields);
  }

  // --- Weather Toggle Memory ---
  static const String _autoWeatherKey = 'auto_fetch_weather';

  static Future<bool> getAutoWeatherEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoWeatherKey) ?? true; // Defaults to ON
  }

  static Future<void> setAutoWeatherEnabled(bool isEnabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoWeatherKey, isEnabled);
  }
}
