class FlightRecord {
  final int? id;
  final DateTime date;
  final String aircraftId;
  final String aircraftType;
  final String departure;
  final String route;
  final String arrival;
  final double distance;
  final double totalTime;
  final double night;
  final double actualInstrument;
  final double simulatedInstrument;
  final double simulator;
  final double pic;
  final double sic;
  final double dualReceived;
  final double dualGiven;
  final double solo;
  final double crossCountry;
  final double dualReceivedNight;
  final double picNight;
  final double xcNight;
  final String flightRule;
  final double totalDuty;
  final int dayTakeoffs;
  final int dayLandings;
  final int nightTakeoffs;
  final int nightLandings;
  final String approach1;
  final String approach2;
  final String approach3;
  final int holds;
  final String remarks;

  // AIRCRAFT PROFILE FIELDS ---
  final String aircraftClass;
  final String engineType;
  final bool isComplex;
  final bool isRetractable;
  final bool isHighPerformance;
  final bool isTAA;

  // --- Professional Fields ---
  final double? hobbsStart;
  final double? hobbsEnd;
  final double? tachStart;
  final double? tachEnd;
  final String? blockOut;
  final String? blockIn;
  final String? simulatorType;
  final String? instructorName;
  final String? instructorCertificate;
  final String? instructorSignaturePath;
  final String? approachType;
  final bool isSimulatedFlight;

  FlightRecord({
    this.id,
    required this.date,
    required this.aircraftId,
    required this.aircraftType,
    required this.departure,
    required this.route,
    required this.arrival,

    // Default aircraft profiles
    this.aircraftClass = 'ASEL (Airplane Single-Engine Land)',
    this.engineType = 'Piston',
    this.isRetractable = false,
    this.isComplex = false,
    this.isHighPerformance = false,
    this.isTAA = false,
    this.distance = 0.0,
    this.totalTime = 0.0,
    this.night = 0.0,
    this.actualInstrument = 0.0,
    this.simulatedInstrument = 0.0,
    this.simulator = 0.0,
    this.pic = 0.0,
    this.sic = 0.0,
    this.dualReceived = 0.0,
    this.dualGiven = 0.0,
    this.solo = 0.0,
    this.crossCountry = 0.0,
    this.dualReceivedNight = 0.0,
    this.picNight = 0.0,
    this.xcNight = 0.0,
    this.flightRule = 'Part 91',
    this.totalDuty = 0.0,
    this.dayTakeoffs = 0,
    this.dayLandings = 0,
    this.nightTakeoffs = 0,
    this.nightLandings = 0,
    this.approach1 = '',
    this.approach2 = '',
    this.approach3 = '',
    this.holds = 0,
    this.remarks = '',
    this.hobbsStart,
    this.hobbsEnd,
    this.tachStart,
    this.tachEnd,
    this.blockOut,
    this.blockIn,
    this.simulatorType,
    this.instructorName,
    this.instructorCertificate,
    this.instructorSignaturePath,
    this.approachType,
    this.isSimulatedFlight = false,
  });
}
