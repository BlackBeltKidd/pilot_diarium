import 'dart:math';

class Airport {
  final String code; // e.g., KJFK or TJSJ
  final String name;
  final String city;
  final String country;
  final double lat;
  final double lon;

  const Airport({
    required this.code,
    required this.name,
    required this.city,
    required this.country,
    required this.lat,
    required this.lon,
  });

  // Displays nicely in the dropdown (e.g., "KJFK - John F Kennedy Intl")
  String get displayName => '$code - $name';

  // --- THE HAVERSINE FORMULA ---
  // Calculates the great-circle distance between two airports in Nautical Miles
  static double calculateDistanceNM(Airport from, Airport to) {
    const double earthRadiusNm = 3440.065; // Earth radius in nautical miles
    
    // Convert degrees to radians
    double lat1 = from.lat * pi / 180.0;
    double lon1 = from.lon * pi / 180.0;
    double lat2 = to.lat * pi / 180.0;
    double lon2 = to.lon * pi / 180.0;

    double dLat = lat2 - lat1;
    double dLon = lon2 - lon1;

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);
    
    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    
    return earthRadiusNm * c;
  }
}