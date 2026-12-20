import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/airport.dart';

class AirportApiService {
  /// Reaches out to the internet, trying API Ninjas first, then falling back to FAA Data
  static Future<Airport?> fetchAirportLive(String code) async {
    final queryCode = code.toUpperCase().trim();

    // Tier 1 Attempt: API Ninjas (Requires User's API Key)
    Airport? airport = await _fetchFromApiNinjas(queryCode);

    if (airport != null) {
      return airport;
    }

    // Tier 2 Fallback: AviationAPI (FAA Data - No Key Required)
    debugPrint('Falling back to FAA Data...');
    return await _fetchFromFaa(queryCode);
  }

  // --- TIER 1: API NINJAS ---
  static Future<Airport?> _fetchFromApiNinjas(String code) async {
    try {
      // 1. Fetch the user's custom API key from local memory
      final prefs = await SharedPreferences.getInstance();
      final apiKey = prefs.getString('api_ninjas_key');

      // 2. If the user hasn't added a key yet, abort and trigger the FAA fallback
      if (apiKey == null || apiKey.trim().isEmpty) {
        debugPrint('No API Ninjas key found in Settings. Skipping Tier 1.');
        return null;
      }

      // 3. If they have a key, run the search!
      final url =
          Uri.parse('https://api.api-ninjas.com/v1/airports?icao=$code');
      final response =
          await http.get(url, headers: {'X-Api-Key': apiKey.trim()});

      if (response.statusCode == 200) {
        final List<dynamic> dataList = json.decode(response.body);
        if (dataList.isNotEmpty) {
          final data = dataList.first;
          return Airport(
            code: code,
            name: data['name'] ?? 'Unknown Airport',
            city: data['city'] ?? 'Unknown City',
            country: data['country'] ?? 'Unknown',
            lat: double.tryParse(data['latitude'].toString()) ?? 0.0,
            lon: double.tryParse(data['longitude'].toString()) ?? 0.0,
          );
        }
      }
      return null;
    } catch (e) {
      debugPrint('Network Error reaching API Ninjas: $e');
      return null;
    }
  }

  // --- TIER 2: FAA DATA (AviationAPI) ---
  static Future<Airport?> _fetchFromFaa(String code) async {
    try {
      final url =
          Uri.parse('https://api.aviationapi.com/v1/airports?apt=$code');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final Map<String, dynamic> dataMap = json.decode(response.body);

        if (dataMap.containsKey(code) && dataMap[code].isNotEmpty) {
          final data = dataMap[code][0];

          return Airport(
            code: code,
            name: data['facility_name'] ?? 'Unknown Airport',
            city: data['city'] ?? 'Unknown City',
            country: data['country'] ?? 'USA',
            lat: double.tryParse(data['lat'].toString()) ?? 0.0,
            lon: double.tryParse(data['lon'].toString()) ?? 0.0,
          );
        }
      }
      debugPrint('FAA Database Error: Airport $code not found.');
      return null;
    } catch (e) {
      debugPrint('Network Error reaching FAA Database: $e');
      return null;
    }
  }
}
