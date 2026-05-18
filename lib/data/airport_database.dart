import '../models/airport.dart';

class AirportDatabase {
  // Master list of all airports found in Pilot's LogTen History
  static const List<Airport> airports = [
    // --- PUERTO RICO & CARIBBEAN ---
    Airport(code: 'TJIG', name: 'Isla Grande', city: 'San Juan', country: 'PR', lat: 18.4566, lon: -66.0982),
    Airport(code: 'TJSJ', name: 'Luis Muñoz Marín', city: 'San Juan', country: 'PR', lat: 18.4394, lon: -66.0018),
    Airport(code: 'TJBQ', name: 'Rafael Hernández', city: 'Aguadilla', country: 'PR', lat: 18.4949, lon: -67.1294),
    Airport(code: 'TJAB', name: 'Antonio Juarbe Pol', city: 'Arecibo', country: 'PR', lat: 18.4505, lon: -66.6745),
    Airport(code: 'TJVQ', name: 'Benjamín Rivera Noriega', city: 'Culebra', country: 'PR', lat: 18.3118, lon: -65.3047),
    Airport(code: 'TNCM', name: 'Princess Juliana', city: 'St Maarten', country: 'SXM', lat: 18.0410, lon: -63.1089),
    Airport(code: 'TQPF', name: 'Clayton J. Lloyd', city: 'The Valley', country: 'Anguilla', lat: 18.2048, lon: -63.0550),
    Airport(code: 'TKPK', name: 'Robert L. Bradshaw', city: 'Basseterre', country: 'St Kitts', lat: 17.3112, lon: -62.7187),
    Airport(code: 'TKPN', name: 'Vance W. Amory', city: 'Charlestown', country: 'Nevis', lat: 17.2056, lon: -62.5898),
    Airport(code: 'TAPA', name: 'V. C. Bird Intl', city: 'St. John\'s', country: 'Antigua', lat: 17.1367, lon: -61.7927),
    Airport(code: 'TFFR', name: 'Pointe-à-Pitre', city: 'Pointe-à-Pitre', country: 'Guadeloupe', lat: 16.2653, lon: -61.5318),
    Airport(code: 'TDPD', name: 'Douglas-Charles', city: 'Marigot', country: 'Dominica', lat: 15.5470, lon: -61.3000),
    Airport(code: 'TFFF', name: 'Martinique Aimé Césaire', city: 'Fort-de-France', country: 'Martinique', lat: 14.5910, lon: -61.0032),
    Airport(code: 'TLPC', name: 'George F. L. Charles', city: 'Castries', country: 'St Lucia', lat: 14.0200, lon: -60.9933),
    Airport(code: 'TVSA', name: 'Argyle Intl', city: 'Argyle', country: 'St Vincent', lat: 13.1558, lon: -61.1478),
    Airport(code: 'TGPY', name: 'Maurice Bishop Intl', city: 'St. George\'s', country: 'Grenada', lat: 12.0042, lon: -61.7861),
    Airport(code: 'TTPP', name: 'Piarco Intl', city: 'Port of Spain', country: 'Trinidad', lat: 10.5954, lon: -61.3372),
    Airport(code: 'TUPJ', name: 'Terrance B. Lettsome', city: 'Beef Island', country: 'BVI', lat: 18.4447, lon: -64.5431),
    Airport(code: 'SYEC', name: 'Eugene F. Correia', city: 'Georgetown', country: 'Guyana', lat: 6.8045, lon: -58.1054),

    // --- VIRGINIA, DC & MID-ATLANTIC ---
    Airport(code: 'KJYO', name: 'Leesburg Executive', city: 'Leesburg', country: 'USA', lat: 39.0780, lon: -77.5575),
    Airport(code: 'KOKV', name: 'Winchester Regional', city: 'Winchester', country: 'USA', lat: 39.1435, lon: -78.1444),
    Airport(code: 'KMRB', name: 'Eastern WV Regional', city: 'Martinsburg', country: 'USA', lat: 39.4022, lon: -77.9826),
    Airport(code: 'KCHO', name: 'Charlottesville-Albemarle', city: 'Charlottesville', country: 'USA', lat: 38.1386, lon: -78.4529),
    Airport(code: 'KLUA', name: 'Luray Caverns', city: 'Luray', country: 'USA', lat: 38.6669, lon: -78.5015),
    Airport(code: 'KHEF', name: 'Manassas Regional', city: 'Manassas', country: 'USA', lat: 38.7214, lon: -77.5154),
    Airport(code: 'KFRR', name: 'Front Royal-Warren', city: 'Front Royal', country: 'USA', lat: 38.8804, lon: -78.2526),
    Airport(code: 'KOMH', name: 'Orange County', city: 'Orange', country: 'USA', lat: 38.2471, lon: -78.0460),
    Airport(code: 'KCJR', name: 'Culpeper Regional', city: 'Culpeper', country: 'USA', lat: 38.5268, lon: -77.8590),
    Airport(code: 'KSHD', name: 'Shenandoah Valley', city: 'Weyers Cave', country: 'USA', lat: 38.2639, lon: -78.8964),
    Airport(code: 'KHWY', name: 'Warrenton-Fauquier', city: 'Warrenton', country: 'USA', lat: 38.5861, lon: -77.7112),
    Airport(code: 'KRIC', name: 'Richmond Intl', city: 'Richmond', country: 'USA', lat: 37.5052, lon: -77.3197),
    Airport(code: 'KHGR', name: 'Hagerstown Regional', city: 'Hagerstown', country: 'USA', lat: 39.7077, lon: -77.7295),
    Airport(code: 'KESN', name: 'Easton', city: 'Easton', country: 'USA', lat: 38.8042, lon: -76.0690),
    Airport(code: 'KMTN', name: 'Martin State', city: 'Baltimore', country: 'USA', lat: 39.3255, lon: -76.4137),
    Airport(code: 'KCBE', name: 'Greater Cumberland', city: 'Cumberland', country: 'USA', lat: 39.6152, lon: -78.7601),
    Airport(code: 'KTHV', name: 'York', city: 'York', country: 'USA', lat: 39.9174, lon: -76.8732),
    Airport(code: 'KBLM', name: 'Monmouth Executive', city: 'Belmar', country: 'USA', lat: 40.1837, lon: -74.1265),
    Airport(code: 'KISP', name: 'Long Island MacArthur', city: 'Islip', country: 'USA', lat: 40.7952, lon: -73.1002),

    // --- FLORIDA & THE SOUTH ---
    Airport(code: 'KCRG', name: 'Jacksonville Executive', city: 'Jacksonville', country: 'USA', lat: 30.3363, lon: -81.5143),
    Airport(code: 'KBQK', name: 'Brunswick Golden Isles', city: 'Brunswick', country: 'USA', lat: 31.2588, lon: -81.4663),
    Airport(code: 'KFHB', name: 'Fernandina Beach', city: 'Fernandina Beach', country: 'USA', lat: 30.6119, lon: -81.4613),
    Airport(code: 'KFIN', name: 'Flagler Executive', city: 'Palm Coast', country: 'USA', lat: 29.4673, lon: -81.2069),
    Airport(code: 'KDAB', name: 'Daytona Beach Intl', city: 'Daytona Beach', country: 'USA', lat: 29.1799, lon: -81.0580),
    Airport(code: 'KLCQ', name: 'Lake City Gateway', city: 'Lake City', country: 'USA', lat: 30.1820, lon: -82.5765),
    Airport(code: 'KVQQ', name: 'Cecil Airport', city: 'Jacksonville', country: 'USA', lat: 30.2187, lon: -81.8766),
    Airport(code: 'KMLB', name: 'Melbourne Orlando Intl', city: 'Melbourne', country: 'USA', lat: 28.1027, lon: -80.6453),
    Airport(code: 'KOCF', name: 'Ocala Intl', city: 'Ocala', country: 'USA', lat: 29.1734, lon: -82.2241),
    Airport(code: 'KAPH', name: 'Zephyrhills Muni', city: 'Zephyrhills', country: 'USA', lat: 28.2282, lon: -82.1559),
    Airport(code: 'KAPF', name: 'Naples Muni', city: 'Naples', country: 'USA', lat: 26.1524, lon: -81.7750),
    Airport(code: 'KCTY', name: 'Cross City', city: 'Cross City', country: 'USA', lat: 29.6366, lon: -83.1042),
    Airport(code: 'KTLH', name: 'Tallahassee Intl', city: 'Tallahassee', country: 'USA', lat: 30.3965, lon: -84.3503),
    Airport(code: 'KSSI', name: 'St. Simons Island', city: 'St. Simons', country: 'USA', lat: 31.1534, lon: -81.3831),
    Airport(code: 'KSAV', name: 'Savannah/Hilton Head', city: 'Savannah', country: 'USA', lat: 32.1276, lon: -81.2021),
    Airport(code: 'KAYS', name: 'Waycross-Ware County', city: 'Waycross', country: 'USA', lat: 31.2492, lon: -82.3936),
    Airport(code: 'KJQF', name: 'Concord Regional', city: 'Concord', country: 'USA', lat: 35.3878, lon: -80.7090),
    Airport(code: 'KGSO', name: 'Piedmont Triad Intl', city: 'Greensboro', country: 'USA', lat: 36.0977, lon: -79.9373),
    Airport(code: 'KFDW', name: 'Fairfield County', city: 'Winnsboro', country: 'USA', lat: 34.3217, lon: -81.1089),

    // --- WEST, MIDWEST & CROSS COUNTRY ---
    Airport(code: 'KIWA', name: 'Phoenix-Mesa Gateway', city: 'Mesa', country: 'USA', lat: 33.3078, lon: -111.6555),
    Airport(code: 'KNYL', name: 'Yuma Intl', city: 'Yuma', country: 'USA', lat: 32.6566, lon: -114.6060),
    Airport(code: 'KCRQ', name: 'McClellan-Palomar', city: 'Carlsbad', country: 'USA', lat: 33.1283, lon: -117.2800),
    Airport(code: 'KFAT', name: 'Fresno Yosemite', city: 'Fresno', country: 'USA', lat: 36.7762, lon: -119.7181),
    Airport(code: 'KTUS', name: 'Tucson Intl', city: 'Tucson', country: 'USA', lat: 32.1161, lon: -110.9410),
    Airport(code: 'KPKB', name: 'Mid-Ohio Valley', city: 'Parkersburg', country: 'USA', lat: 39.3451, lon: -81.4392),
    Airport(code: 'KOXD', name: 'Miami University', city: 'Oxford', country: 'USA', lat: 39.5226, lon: -84.7709),
    Airport(code: 'KMTO', name: 'Coles County Memorial', city: 'Mattoon', country: 'USA', lat: 39.4781, lon: -88.2806),
    Airport(code: '3LF', name: 'Litchfield Muni', city: 'Litchfield', country: 'USA', lat: 39.1666, lon: -89.6750),
    Airport(code: 'KLXT', name: 'Lee\'s Summit Muni', city: 'Lee\'s Summit', country: 'USA', lat: 38.9587, lon: -94.3725),
    Airport(code: 'KLEX', name: 'Blue Grass', city: 'Lexington', country: 'USA', lat: 38.0365, lon: -84.6059),
    Airport(code: 'KOKC', name: 'Will Rogers World', city: 'Oklahoma City', country: 'USA', lat: 35.3931, lon: -97.6007),
    Airport(code: 'KRCO', name: 'El Reno Regional', city: 'El Reno', country: 'USA', lat: 35.4722, lon: -98.0003),
    Airport(code: 'KCHK', name: 'Chickasha Muni', city: 'Chickasha', country: 'USA', lat: 35.0967, lon: -97.9678),
    Airport(code: 'KBKL', name: 'Burke Lakefront', city: 'Cleveland', country: 'USA', lat: 41.5175, lon: -81.6833),
  ];

  // Helper method to look up an airport by its exact ICAO/FAA code
  static Airport? getAirportByCode(String code) {
    try {
      return airports.firstWhere((a) => a.code.toUpperCase() == code.toUpperCase());
    } catch (e) {
      return null; 
    }
  }
}