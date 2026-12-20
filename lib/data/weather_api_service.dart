import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class WeatherApiService {
  static const String _baseUrl = 'https://aviationweather.gov/api/data/metar';

  static Future<String?> getHistoricalMetar(
      String airportCode, DateTime targetDate, TimeOfDay targetTime) async {
    if (airportCode.isEmpty || airportCode.length < 3) return null;

    String safeAirport = airportCode.trim().toUpperCase();
    if (safeAirport.length == 3 &&
        RegExp(r'^[A-Z]{3}$').hasMatch(safeAirport)) {
      safeAirport = 'K$safeAirport';
    }

    try {
      DateTime localDateTime = DateTime(targetDate.year, targetDate.month,
          targetDate.day, targetTime.hour, targetTime.minute);
      DateTime zuluTime = localDateTime.toUtc();

      // THE FIX: Prevent asking for future weather (Causes Error 400)
      if (zuluTime.isAfter(DateTime.now().toUtc())) {
        zuluTime = DateTime.now().toUtc();
      }

      String formattedDate = '${zuluTime.year}'
          '${zuluTime.month.toString().padLeft(2, '0')}'
          '${zuluTime.day.toString().padLeft(2, '0')}_'
          '${zuluTime.hour.toString().padLeft(2, '0')}'
          '${zuluTime.minute.toString().padLeft(2, '0')}Z';

      var url = Uri.parse(
          '$_baseUrl?ids=$safeAirport&format=json&date=$formattedDate');

      var response = await http.get(url, headers: {
        'User-Agent': 'PilotLogbookApp/1.0',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 5));

      // THE FIX: If the Government API rejects the date format (Error 400), fallback to the latest METAR
      if (response.statusCode == 400) {
        url = Uri.parse('$_baseUrl?ids=$safeAirport&format=json');
        response = await http.get(url, headers: {
          'User-Agent': 'PilotLogbookApp/1.0',
          'Accept': 'application/json',
        }).timeout(const Duration(seconds: 5));
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded[0]['rawOb'] != null) {
          return decoded[0]['rawOb'].toString();
        } else if (decoded is Map && decoded['rawOb'] != null) {
          return decoded['rawOb'].toString();
        }
        return "WX ERROR: No METAR data found for $safeAirport.";
      } else if (response.statusCode == 204) {
        return "WX ERROR: No history found for $safeAirport (15-day limit).";
      } else {
        return "WX ERROR: API returned Code ${response.statusCode}";
      }
    } catch (e) {
      debugPrint("Weather API Error: $e");
      return "WX ERROR: Connection failed. Check Internet/Permissions.";
    }
  }

  static Future<String?> getHistoricalTaf(
      String airportCode, DateTime targetDate, TimeOfDay targetTime) async {
    if (airportCode.isEmpty || airportCode.length < 3) return null;

    String safeAirport = airportCode.trim().toUpperCase();
    if (safeAirport.length == 3 &&
        RegExp(r'^[A-Z]{3}$').hasMatch(safeAirport)) {
      safeAirport = 'K$safeAirport';
    }

    try {
      DateTime localDateTime = DateTime(targetDate.year, targetDate.month,
          targetDate.day, targetTime.hour, targetTime.minute);
      DateTime zuluTime = localDateTime.toUtc();

      if (zuluTime.isAfter(DateTime.now().toUtc())) {
        zuluTime = DateTime.now().toUtc();
      }

      String formattedDate =
          '${zuluTime.year}${zuluTime.month.toString().padLeft(2, '0')}${zuluTime.day.toString().padLeft(2, '0')}_${zuluTime.hour.toString().padLeft(2, '0')}${zuluTime.minute.toString().padLeft(2, '0')}Z';

      // Hit the TAF endpoint instead of METAR
      var url = Uri.parse(
          'https://aviationweather.gov/api/data/taf?ids=$safeAirport&format=json&date=$formattedDate');
      var response = await http.get(url, headers: {
        'User-Agent': 'PilotLogbookApp/1.0',
        'Accept': 'application/json'
      }).timeout(const Duration(seconds: 5));

      if (response.statusCode == 400) {
        url = Uri.parse(
            'https://aviationweather.gov/api/data/taf?ids=$safeAirport&format=json');
        response = await http.get(url, headers: {
          'User-Agent': 'PilotLogbookApp/1.0',
          'Accept': 'application/json'
        }).timeout(const Duration(seconds: 5));
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        // TAFs use 'rawTAF' instead of 'rawOb'
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded[0]['rawTAF'] != null) {
          return decoded[0]['rawTAF'].toString();
        } else if (decoded is Map && decoded['rawTAF'] != null) {
          return decoded['rawTAF'].toString();
        }
      }
      return null; // Fails silently if the airport doesn't publish TAFs
    } catch (e) {
      return null;
    }
  }
}
