import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AircraftApiService {
  
  static Future<Map<String, String>?> fetchAircraftDetails(String tailNumber) async {
    String safeTail = tailNumber.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (safeTail.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final String apiKey = prefs.getString('rapid_api_key') ?? '';

    if (apiKey.isEmpty) {
      debugPrint("API search aborted: No RapidAPI Key found.");
      return null;
    }

    try {
      final url = Uri.parse('https://aerodatabox.p.rapidapi.com/aircrafts/reg/$safeTail');
      final response = await http.get(url, headers: {
        'X-RapidAPI-Key': apiKey,
        'X-RapidAPI-Host': 'aerodatabox.p.rapidapi.com'
      }).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        String typeCode = data['typeCode']?.toString() ?? 
                          data['iataCodeLong']?.toString() ?? 
                          data['icaoAircraftClass']?.toString() ?? 
                          data['modelCode']?.toString() ?? '';

        String typeName = data['typeName']?.toString() ?? '';
        String model = data['model']?.toString() ?? '';
        String manufacturer = data['manufacturer']?.toString() ?? 
                              data['productionLine']?.toString() ?? '';

        String description = typeName;
        if (description.isEmpty) {
          description = [manufacturer, model].where((s) => s.isNotEmpty).join(' ').trim();
        }

        if (typeCode.isEmpty && description.isEmpty) {
          return null; 
        }

        if (typeCode.isEmpty) typeCode = description;
        if (description.isEmpty) description = typeCode;

        // ==========================================
        // NEW FEATURE: SMART CATEGORY & ENGINE EXTRACTOR
        // ==========================================
        
        // 1. Determine Engine Type (Maps AeroDataBox to your Dropdowns)
        String rawEngine = data['engineType']?.toString().toLowerCase() ?? '';
        String appEngineType = 'Piston'; // Safe Default
        
        if (rawEngine.contains('jet') || rawEngine.contains('turbofan')) {
          appEngineType = 'Jet / Turbofan';
        } else if (rawEngine.contains('turboprop')) {
          appEngineType = 'Turboprop';
        } else if (rawEngine.contains('turboshaft')) {
          appEngineType = 'Turboshaft';
        } else if (rawEngine.contains('electric')) {
          appEngineType = 'Electric';
        }
        
        // 2. Determine Category / Class (Single vs Multi Engine)
        int engines = data['numEngines'] ?? 1;
        String appClass = 'ASEL (Airplane Single-Engine Land)'; // Safe Default
        
        String fullDesc = description.toLowerCase();
        if (fullDesc.contains('rotorcraft') || fullDesc.contains('helicopter') || fullDesc.contains('robinson') || fullDesc.contains('bell')) {
          appClass = 'Rotorcraft / Helicopter';
        } else if (engines > 1) {
          appClass = 'AMEL (Airplane Multi-Engine Land)';
        }

        return {
          'type': typeCode, 
          'description': description,
          'engineType': appEngineType, // Passed to UI
          'aircraftClass': appClass,   // Passed to UI
        };
      }
      
      return null; 
      
    } catch (e) {
      debugPrint("Aircraft API Error: $e");
      return null; 
    }
  }
}