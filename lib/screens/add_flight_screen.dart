import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:signature/signature.dart';
import '../database/database_helper.dart';
import '../models/flight_record.dart';
import '../models/airport.dart';
import '../data/airport_database.dart';
import '../data/airport_api_service.dart';
import '../data/weather_api_service.dart';
import '../data/aircraft_api_service.dart';
import '../managers/visibility_manager.dart';
import '../widgets/decimal_time_field.dart';
import 'visibility_settings_screen.dart';

class AddFlightScreen extends StatefulWidget {
  final Map<String, dynamic>? existingFlight;
  const AddFlightScreen({super.key, this.existingFlight});

  @override
  State<AddFlightScreen> createState() => _AddFlightScreenState();
}

class _AddFlightScreenState extends State<AddFlightScreen> {
  final _formKey = GlobalKey<FormState>();

  int? _existingFlightId;
  List<String> _visibleFields = [];
  bool _isLoading = true;
  String _loggedRole = 'PIC';
  String _selectedFlightRule = 'Part 91';
  String _selectedSimType = 'FTD';

  String? _apiFetchedClass;
  String? _apiFetchedEngine;

  bool _isStudent = false;
  bool _isInstructor = false;
  bool _isCommercial = false;
  bool _autoFetchWeather = true;
  bool _isSaving = false;
  String _lastTotalTime = '';
  String _lastNightTime = '';
  List<Map<String, dynamic>> _allFlights = [];
  DateTime _selectedDate = DateTime.now();

  // Controllers
  final _tailController = TextEditingController();
  final _typeController = TextEditingController();
  final _fromController = TextEditingController();
  final _routeController = TextEditingController();
  final _toController = TextEditingController();
  final _distanceController = TextEditingController();
  final _hobbsStartController = TextEditingController();
  final _hobbsEndController = TextEditingController();
  final _tachStartController = TextEditingController();
  final _tachEndController = TextEditingController();

  final _instructorNameController = TextEditingController();
  final _instructorCertController = TextEditingController();

  final SignatureController _sigController = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.black,
    exportBackgroundColor: Colors.transparent,
  );
  String? _existingSignaturePath;

  final _totalTimeController = TextEditingController();
  final _picController = TextEditingController();
  final _sicController = TextEditingController();
  final _xcController = TextEditingController();
  final _xcNightController = TextEditingController();
  final _nightController = TextEditingController();
  final _actualInstController = TextEditingController();
  final _simInstController = TextEditingController();
  final _simulatorController = TextEditingController();
  final _holdsController = TextEditingController();
  final _dualGivenController = TextEditingController();
  final _dualReceivedController = TextEditingController();
  final _dayLdgController = TextEditingController();
  final _nightLdgController = TextEditingController();

  final List<TextEditingController> _approachTypeCtrls = [];
  final List<TextEditingController> _approachDestCtrls = [];

  TimeOfDay? _onDutyTime;
  TimeOfDay? _offDutyTime;
  TimeOfDay? _blockOutTime;
  TimeOfDay? _blockInTime;
  final _totalDutyController = TextEditingController();
  final _remarksController = TextEditingController();

  bool get _isLocked =>
      _existingSignaturePath != null && _existingSignaturePath!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadVisibilitySettings();
    _loadAllFlights();

    if (widget.existingFlight != null) {
      _populateFieldsForEdit(widget.existingFlight!);
    } else {
      _approachTypeCtrls.add(TextEditingController());
      _approachDestCtrls.add(TextEditingController());
    }

    _totalTimeController.addListener(_calculateAutoFills);
    _nightController.addListener(_calculateAutoFills);
    _distanceController.addListener(_calculateAutoFills);
    _fromController.addListener(_calculateAutoFills);
    _toController.addListener(_calculateAutoFills);

    _tailController.addListener(_autoFillAircraftTypeLocal);
    _hobbsStartController.addListener(_calculateAutoTotal);
    _hobbsEndController.addListener(_calculateAutoTotal);
    _tachStartController.addListener(_calculateAutoTotal);
    _tachEndController.addListener(_calculateAutoTotal);

    _dualReceivedController.addListener(() => setState(() {}));
  }

  String _safeStr(dynamic val) =>
      (val == null || val == 0 || val == 0.0) ? '' : val.toString();

  TimeOfDay? _parseTimeOfDay(String? timeStr) {
    if (timeStr == null || timeStr.isEmpty || !timeStr.contains(':')) {
      return null;
    }
    final parts = timeStr.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  void _populateFieldsForEdit(Map<String, dynamic> f) {
    _existingFlightId = f['id'];
    _selectedDate = f['date'] != null
        ? (DateTime.tryParse(f['date'].toString()) ?? DateTime.now())
        : DateTime.now();
    _tailController.text = f['aircraftId']?.toString() ?? '';
    _typeController.text = f['aircraftType']?.toString() ?? '';
    _fromController.text = f['departure']?.toString() ?? '';
    _routeController.text = f['route']?.toString() ?? '';
    _toController.text = f['arrival']?.toString() ?? '';
    _distanceController.text = _safeStr(f['distance']);
    _totalTimeController.text = _safeStr(f['totalTime']);
    _picController.text = _safeStr(f['pic']);
    _sicController.text = _safeStr(f['sic']);
    _xcController.text = _safeStr(f['crossCountry']);
    _xcNightController.text = _safeStr(f['xcNight']);
    _nightController.text = _safeStr(f['night']);
    _actualInstController.text = _safeStr(f['actualInstrument']);
    _simInstController.text = _safeStr(f['simulatedInstrument']);
    _simulatorController.text = _safeStr(f['simulator']);
    _dualGivenController.text = _safeStr(f['dualGiven']);
    _dualReceivedController.text = _safeStr(f['dualReceived']);
    _dayLdgController.text = _safeStr(f['dayLandings']);
    _nightLdgController.text = _safeStr(f['nightLandings']);
    _holdsController.text = _safeStr(f['holds']);
    _totalDutyController.text = _safeStr(f['totalDuty']);
    _remarksController.text = f['remarks']?.toString() ?? '';
    _hobbsStartController.text = _safeStr(f['hobbsStart']);
    _hobbsEndController.text = _safeStr(f['hobbsEnd']);
    _tachStartController.text = _safeStr(f['tachStart']);
    _tachEndController.text = _safeStr(f['tachEnd']);
    _instructorNameController.text = f['instructorName']?.toString() ?? '';
    _instructorCertController.text =
        f['instructorCertificate']?.toString() ?? '';
    _existingSignaturePath = f['instructorSignaturePath']?.toString();
    _blockOutTime = _parseTimeOfDay(f['blockOut']?.toString());
    _blockInTime = _parseTimeOfDay(f['blockIn']?.toString());

    final picVal = double.tryParse(_picController.text) ?? 0.0;
    final sicVal = double.tryParse(_sicController.text) ?? 0.0;
    final dualGivenVal = double.tryParse(_dualGivenController.text) ?? 0.0;
    final dualRcvdVal = double.tryParse(_dualReceivedController.text) ?? 0.0;
    if (sicVal > 0 && picVal == 0) {
      _loggedRole = 'SIC';
    } else if (dualGivenVal > 0 && picVal == 0) {
      _loggedRole = 'Instructor';
    } else if (dualRcvdVal > 0 && picVal == 0) {
      _loggedRole = 'Student';
    }

    _lastTotalTime = _totalTimeController.text.trim();
    _lastNightTime = _nightController.text.trim();

    _approachTypeCtrls.clear();
    _approachDestCtrls.clear();
    for (int i = 1; i <= 3; i++) {
      String appData = f['approach$i']?.toString() ?? '';
      if (appData.isNotEmpty) {
        final parts = appData.split(' ');
        _approachTypeCtrls.add(TextEditingController(text: parts[0]));
        _approachDestCtrls.add(
          TextEditingController(
            text: parts.length > 1 ? parts.sublist(1).join(' ') : '',
          ),
        );
      }
    }
    if (_approachTypeCtrls.isEmpty) {
      _approachTypeCtrls.add(TextEditingController());
      _approachDestCtrls.add(TextEditingController());
    }

    if (f['simulatorType'] != null &&
        f['simulatorType'].toString().isNotEmpty) {
      _selectedSimType = f['simulatorType'];
    }
    if (f['flightRule'] != null && f['flightRule'].toString().isNotEmpty) {
      _selectedFlightRule = f['flightRule'];
    }
  }

  Future<void> _loadVisibilitySettings() async {
    final prefs = await SharedPreferences.getInstance();
    final fields = await VisibilityManager.getVisibleFields();
    final autoWeather = await VisibilityManager.getAutoWeatherEnabled();
    if (!mounted) return;
    setState(() {
      _isStudent = prefs.getBool('is_student') ?? false;
      _isInstructor = prefs.getBool('is_instructor') ?? false;
      _isCommercial = prefs.getBool('is_commercial') ?? false;
      _visibleFields = fields;
      _isLoading = false;
      _autoFetchWeather = autoWeather;
    });
  }

  Future<void> _loadAllFlights() async {
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();
    if (!mounted) return;
    setState(() => _allFlights = flights);
  }

  void _autoFillAircraftTypeLocal() {
    String currentTail = _tailController.text.trim().toUpperCase();
    if (currentTail.isNotEmpty) {
      try {
        final lastFlight = _allFlights.firstWhere(
          (f) => f['aircraftId'].toString().toUpperCase() == currentTail,
        );
        if (lastFlight.isNotEmpty && _typeController.text.isEmpty) {
          setState(
              () => _typeController.text = lastFlight['aircraftType'] ?? '');
        }
      } catch (_) {
        // Silently allow manual aircraft type entry if tail is not in flight history.
      }
    }
  }

  void _calculateAutoTotal() {
    if (_isLocked) return;

    double? calculatedDecimal;

    // 1. Prioritize Block Time (Clock Math)
    if (_blockOutTime != null && _blockInTime != null) {
      int startMin = _blockOutTime!.hour * 60 + _blockOutTime!.minute;
      int endMin = _blockInTime!.hour * 60 + _blockInTime!.minute;

      int diffMin = endMin - startMin;
      if (diffMin < 0) {
        diffMin += 1440;
      }
      calculatedDecimal = diffMin / 60.0;
    }
    // 2. Fallback to Hobbs if Block Times are blank
    else if (_hobbsStartController.text.isNotEmpty &&
        _hobbsEndController.text.isNotEmpty) {
      double? start = double.tryParse(_hobbsStartController.text);
      double? end = double.tryParse(_hobbsEndController.text);
      if (start != null && end != null && end >= start) {
        calculatedDecimal = end - start;
      }
    }
    // 3. Fallback to Tach if both Block and Hobbs are blank
    else if (_tachStartController.text.isNotEmpty &&
        _tachEndController.text.isNotEmpty) {
      double? start = double.tryParse(_tachStartController.text);
      double? end = double.tryParse(_tachEndController.text);
      if (start != null && end != null && end >= start) {
        calculatedDecimal = end - start;
      }
    }

    if (calculatedDecimal != null) {
      String newTimeStr = calculatedDecimal.toStringAsFixed(1);
      if (_totalTimeController.text != newTimeStr) {
        _totalTimeController.text = newTimeStr;
      }
    }
  }

  void _calculateAutoFills() {
    if (_isLocked) return;

    double t = double.tryParse(_totalTimeController.text) ?? 0.0;
    double d = double.tryParse(_distanceController.text) ?? 0.0;
    double n = double.tryParse(_nightController.text) ?? 0.0;

    String currentTotal = _totalTimeController.text.trim();
    String currentNight = _nightController.text.trim();

    setState(() {
      if (_loggedRole == 'PIC' &&
          (_picController.text.isEmpty ||
              _picController.text == _lastTotalTime ||
              _picController.text == t.toString())) {
        _picController.text = currentTotal;
      } else if (_loggedRole == 'SIC' &&
          (_sicController.text.isEmpty ||
              _sicController.text == _lastTotalTime ||
              _sicController.text == t.toString())) {
        _sicController.text = currentTotal;
      }

      if (_isInstructor &&
          (_dualGivenController.text.isEmpty ||
              _dualGivenController.text == _lastTotalTime ||
              _dualGivenController.text == t.toString())) {
        _dualGivenController.text = currentTotal;
      }
      if (_isStudent &&
          (_dualReceivedController.text.isEmpty ||
              _dualReceivedController.text == _lastTotalTime ||
              _dualReceivedController.text == t.toString())) {
        _dualReceivedController.text = currentTotal;
      }

      if (d >= 50.0 &&
          (_xcController.text.isEmpty ||
              _xcController.text == _lastTotalTime ||
              _xcController.text == t.toString())) {
        _xcController.text = currentTotal;
      }

      if (d >= 50.0 &&
          (_xcNightController.text.isEmpty ||
              _xcNightController.text == _lastNightTime ||
              _xcNightController.text == n.toString())) {
        _xcNightController.text = currentNight;
      }

      _lastTotalTime = currentTotal;
      _lastNightTime = currentNight;

      String from = _fromController.text.trim();
      String to = _toController.text.trim();

      if (from.length >= 3 && to.length >= 3) {
        bool isDayLdgClearable =
            _dayLdgController.text.isEmpty || _dayLdgController.text == '1';
        bool isNightLdgClearable =
            _nightLdgController.text.isEmpty || _nightLdgController.text == '1';

        if (isDayLdgClearable && isNightLdgClearable) {
          if (t > 0 && n == 0) {
            _dayLdgController.text = '1';
            _nightLdgController.text = '';
          } else if (t > 0 && n >= t) {
            _nightLdgController.text = '1';
            _dayLdgController.text = '';
          } else if (t > 0 && n > 0 && n < t) {
            _dayLdgController.text = '1';
            _nightLdgController.text = '1';
          }
        }
      }
    });
  }

  Future<void> _calculateDistance() async {
    if (_isLocked) return;
    String fromCode = _fromController.text.trim().toUpperCase();
    String toCode = _toController.text.trim().toUpperCase();
    Airport? fromAirport = AirportDatabase.getAirportByCode(fromCode);
    Airport? toAirport = AirportDatabase.getAirportByCode(toCode);
    if (fromAirport == null && fromCode.length >= 3) {
      fromAirport = await AirportApiService.fetchAirportLive(fromCode);
    }
    if (toAirport == null && toCode.length >= 3) {
      toAirport = await AirportApiService.fetchAirportLive(toCode);
    }

    if (fromAirport != null && toAirport != null && mounted) {
      double dist = Airport.calculateDistanceNM(fromAirport, toAirport);
      setState(() {
        _distanceController.text = dist.toStringAsFixed(1);
        _calculateAutoFills();
      });
    }
  }

  void _calculateDuty() {
    if (_isLocked) return;
    if (_onDutyTime != null && _offDutyTime != null) {
      int startMin = _onDutyTime!.hour * 60 + _onDutyTime!.minute;
      int endMin = _offDutyTime!.hour * 60 + _offDutyTime!.minute;
      int diff = (endMin - startMin < 0)
          ? (endMin - startMin + 1440)
          : (endMin - startMin);
      _totalDutyController.text = (diff / 60.0).toStringAsFixed(2);
    }
  }

  String? _formatTime(TimeOfDay? time) {
    if (time == null) return null;
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  String _getApproachStr(int index) {
    if (index < _approachTypeCtrls.length) {
      String t = _approachTypeCtrls[index].text.trim();
      String d = _approachDestCtrls[index].text.trim();
      if (t.isNotEmpty || d.isNotEmpty) return '$t $d'.trim();
    }
    return '';
  }

  Future<void> _saveFlight() async {
    if (_isLocked || _isSaving) return;

    if (_formKey.currentState!.validate()) {
      setState(() => _isSaving = true);

      try {
        if (_autoFetchWeather &&
            _fromController.text.isNotEmpty &&
            !_remarksController.text.contains('DEP:')) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Fetching weather & saving...')),
            );
          }

          TimeOfDay depTarget;
          TimeOfDay arrTarget;

          if (_blockOutTime != null && _blockInTime != null) {
            depTarget = _blockOutTime!;
            arrTarget = _blockInTime!;
          } else if (_onDutyTime != null && _offDutyTime != null) {
            int startMins = (_onDutyTime!.hour * 60) + _onDutyTime!.minute + 60;
            depTarget =
                TimeOfDay(hour: (startMins ~/ 60) % 24, minute: startMins % 60);
            int endMins = (_offDutyTime!.hour * 60) + _offDutyTime!.minute - 30;
            if (endMins < 0) endMins += 1440;
            arrTarget =
                TimeOfDay(hour: (endMins ~/ 60) % 24, minute: endMins % 60);
          } else {
            double totalH = double.tryParse(_totalTimeController.text) ?? 1.0;
            int totalMins = (totalH * 60).toInt();
            DateTime now = DateTime.now();
            arrTarget = TimeOfDay(hour: now.hour, minute: now.minute);
            int depMins = (now.hour * 60) + now.minute - totalMins;
            if (depMins < 0) depMins += 1440;
            depTarget =
                TimeOfDay(hour: (depMins ~/ 60) % 24, minute: depMins % 60);
          }

          int rawStart = depTarget.hour * 60 + depTarget.minute;
          int rawEnd = arrTarget.hour * 60 + arrTarget.minute;
          if (rawEnd < rawStart) rawEnd += 1440;
          int midMinutes = rawStart + ((rawEnd - rawStart) ~/ 2);
          TimeOfDay midTarget =
              TimeOfDay(hour: (midMinutes ~/ 60) % 24, minute: midMinutes % 60);

          Set<String> routeAirports = {};
          if (_routeController.text.isNotEmpty) {
            final parts = _routeController.text.split(RegExp(r'[\s,\-]+'));
            for (var p in parts) {
              String cleanP = p.trim().toUpperCase();
              if (cleanP.length >= 3 &&
                  cleanP != _fromController.text.toUpperCase() &&
                  cleanP != _toController.text.toUpperCase()) {
                routeAirports.add(cleanP);
              }
            }
          }

          String? depWeather = await WeatherApiService.getHistoricalMetar(
            _fromController.text,
            _selectedDate,
            depTarget,
          );
          String? depTaf = await WeatherApiService.getHistoricalTaf(
            _fromController.text,
            _selectedDate,
            depTarget,
          );
          List<String> midWeathers = [];
          for (String apt in routeAirports) {
            String? w = await WeatherApiService.getHistoricalMetar(
              apt,
              _selectedDate,
              midTarget,
            );
            if (w != null) midWeathers.add(w);
          }
          String? arrWeather = _toController.text.isNotEmpty
              ? await WeatherApiService.getHistoricalMetar(
                  _toController.text,
                  _selectedDate,
                  arrTarget,
                )
              : null;
          String? arrTaf = _toController.text.isNotEmpty
              ? await WeatherApiService.getHistoricalTaf(
                  _toController.text,
                  _selectedDate,
                  arrTarget,
                )
              : null;

          String newRemarks = _remarksController.text;
          if (depWeather != null) {
            newRemarks += '${newRemarks.isEmpty ? '' : '\n\n'}DEP: $depWeather';
          }
          if (depTaf != null) {
            newRemarks += '\nDEP TAF: $depTaf';
          }
          for (String mw in midWeathers) {
            newRemarks += '\nENR: $mw';
          }
          if (arrWeather != null) {
            newRemarks += '\nARR: $arrWeather';
          }
          if (arrTaf != null) {
            newRemarks += '\nARR TAF: $arrTaf';
          }

          _remarksController.text = newRemarks.trim();
        }

        String? finalSignaturePath = _existingSignaturePath;

        if (_sigController.isNotEmpty) {
          final Uint8List? sigBytes = await _sigController.toPngBytes();
          if (sigBytes != null) {
            final directory = await getApplicationDocumentsDirectory();
            final String timestamp =
                DateTime.now().millisecondsSinceEpoch.toString();
            final File imageFile = File('${directory.path}/sig_$timestamp.png');
            await imageFile.writeAsBytes(sigBytes);
            finalSignaturePath = imageFile.path;
          }
        }

        final tailUpper = _tailController.text.trim().toUpperCase();
        final typeUpper = _typeController.text.trim().toUpperCase();

        // Resolve aircraft class, engine type, and endorsement flags from Hangar
        String aircraftClass =
            widget.existingFlight?['aircraftClass']?.toString() ??
                _apiFetchedClass ??
                'ASEL (Airplane Single-Engine Land)';
        String engineType = widget.existingFlight?['engineType']?.toString() ??
            _apiFetchedEngine ??
            'Piston';
        bool isComplex = widget.existingFlight?['isComplex'] == 1 ||
            widget.existingFlight?['isComplex'] == true;
        bool isRetractable = widget.existingFlight?['isRetractable'] == 1 ||
            widget.existingFlight?['isRetractable'] == true;
        bool isHighPerformance =
            widget.existingFlight?['isHighPerformance'] == 1 ||
                widget.existingFlight?['isHighPerformance'] == true;
        bool isTAA = widget.existingFlight?['isTAA'] == 1 ||
            widget.existingFlight?['isTAA'] == true;

        bool foundInHangar = false;
        if (tailUpper.isNotEmpty) {
          final hangar = await DatabaseHelper.instance.getFullHangar();
          for (final ac in hangar) {
            if (ac['id'].toString().toUpperCase() == tailUpper) {
              aircraftClass = ac['class']?.toString() ?? aircraftClass;
              engineType = ac['engineType']?.toString() ?? engineType;
              isComplex = ac['isComplex'] == 1;
              isRetractable = ac['isRetractable'] == 1;
              isHighPerformance = ac['isHighPerf'] == 1;
              isTAA = ac['isTAA'] == 1;
              foundInHangar = true;
              break;
            }
          }

          // If new tail was auto-filled via RapidAPI, seed its model before insertFlight
          if (!foundInHangar &&
              typeUpper.isNotEmpty &&
              (_apiFetchedClass != null || _apiFetchedEngine != null)) {
            await DatabaseHelper.instance.insertOrUpdateModel({
              'modelCode': typeUpper,
              'aircraftClass': aircraftClass,
              'engineType': engineType,
              'isComplex': isComplex ? 1 : 0,
              'isRetractable': isRetractable ? 1 : 0,
              'isHighPerf': isHighPerformance ? 1 : 0,
            });
          }
        }

        final newFlight = FlightRecord(
          id: _existingFlightId,
          date: _selectedDate,
          aircraftId: tailUpper,
          aircraftType: typeUpper,
          aircraftClass: aircraftClass,
          engineType: engineType,
          isComplex: isComplex,
          isRetractable: isRetractable,
          isHighPerformance: isHighPerformance,
          isTAA: isTAA,
          departure: _fromController.text.trim().toUpperCase(),
          route: _routeController.text.trim().toUpperCase(),
          arrival: _toController.text.trim().toUpperCase(),
          distance: double.tryParse(_distanceController.text) ?? 0.0,
          totalTime: double.tryParse(_totalTimeController.text) ?? 0.0,
          night: double.tryParse(_nightController.text) ?? 0.0,
          actualInstrument: double.tryParse(_actualInstController.text) ?? 0.0,
          simulatedInstrument: double.tryParse(_simInstController.text) ?? 0.0,
          simulator: double.tryParse(_simulatorController.text) ?? 0.0,
          pic: double.tryParse(_picController.text) ?? 0.0,
          sic: double.tryParse(_sicController.text) ?? 0.0,
          dualReceived: double.tryParse(_dualReceivedController.text) ?? 0.0,
          dualGiven: double.tryParse(_dualGivenController.text) ?? 0.0,
          solo: (widget.existingFlight?['solo'] as num?)?.toDouble() ?? 0.0,
          crossCountry: double.tryParse(_xcController.text) ?? 0.0,
          dualReceivedNight:
              (widget.existingFlight?['dualReceivedNight'] as num?)
                      ?.toDouble() ??
                  0.0,
          picNight:
              (widget.existingFlight?['picNight'] as num?)?.toDouble() ?? 0.0,
          xcNight: double.tryParse(_xcNightController.text) ?? 0.0,
          flightRule: _selectedFlightRule,
          totalDuty: double.tryParse(_totalDutyController.text) ?? 0.0,
          dayTakeoffs: int.tryParse(_dayLdgController.text) ?? 0,
          dayLandings: int.tryParse(_dayLdgController.text) ?? 0,
          nightTakeoffs: int.tryParse(_nightLdgController.text) ?? 0,
          nightLandings: int.tryParse(_nightLdgController.text) ?? 0,
          approach1: _getApproachStr(0),
          approach2: _getApproachStr(1),
          approach3: _getApproachStr(2),
          holds: int.tryParse(_holdsController.text) ?? 0,
          remarks: _remarksController.text,
          hobbsStart: double.tryParse(_hobbsStartController.text),
          hobbsEnd: double.tryParse(_hobbsEndController.text),
          tachStart: double.tryParse(_tachStartController.text),
          tachEnd: double.tryParse(_tachEndController.text),
          blockOut: _formatTime(_blockOutTime),
          blockIn: _formatTime(_blockInTime),
          simulatorType: _selectedSimType,
          instructorName: _instructorNameController.text.isNotEmpty
              ? _instructorNameController.text
              : null,
          instructorCertificate: _instructorCertController.text.isNotEmpty
              ? _instructorCertController.text
              : null,
          instructorSignaturePath: finalSignaturePath,
        );

        if (_existingFlightId != null) {
          await DatabaseHelper.instance.updateFlight(newFlight);
        } else {
          await DatabaseHelper.instance.insertFlight(newFlight);
        }

        if (mounted) Navigator.pop(context, true);
      } catch (e) {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error saving: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    for (var c in _approachTypeCtrls) {
      c.dispose();
    }
    for (var c in _approachDestCtrls) {
      c.dispose();
    }
    _tailController.removeListener(_autoFillAircraftTypeLocal);
    _tailController.dispose();
    _typeController.dispose();
    _fromController.dispose();
    _routeController.dispose();
    _toController.dispose();
    _distanceController.dispose();
    _hobbsStartController.dispose();
    _hobbsEndController.dispose();
    _tachStartController.dispose();
    _tachEndController.dispose();
    _instructorNameController.dispose();
    _instructorCertController.dispose();
    _sigController.dispose();
    _totalTimeController.dispose();
    _picController.dispose();
    _sicController.dispose();
    _xcController.dispose();
    _xcNightController.dispose();
    _nightController.dispose();
    _actualInstController.dispose();
    _simInstController.dispose();
    _simulatorController.dispose();
    _holdsController.dispose();
    _dualGivenController.dispose();
    _dualReceivedController.dispose();
    _dayLdgController.dispose();
    _nightLdgController.dispose();
    _totalDutyController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Widget _buildVisibleRow(Widget? w1, Widget? w2) {
    if (w1 == null && w2 == null) return const SizedBox.shrink();
    if (w1 != null && w2 == null) return Row(children: [Expanded(child: w1)]);
    if (w1 == null && w2 != null) return Row(children: [Expanded(child: w2)]);
    return Row(
      children: [
        Expanded(child: w1!),
        const SizedBox(width: 8),
        Expanded(child: w2!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isEditing = _existingFlightId != null;

    double dualReceivedHours =
        double.tryParse(_dualReceivedController.text) ?? 0.0;
    bool showInstructorFields = dualReceivedHours > 0;

    final availableRules = [
      'Part 91',
      'Part 141',
      'Military',
      if (_isCommercial || _selectedFlightRule == 'Part 121') 'Part 121',
      if (_isCommercial || _selectedFlightRule == 'Part 135') 'Part 135',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Flight' : 'Log Flight'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: "Customize Fields",
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const VisibilitySettingsScreen(),
                ),
              );
              _loadVisibilitySettings();
            },
          )
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLocked)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lock, color: Colors.redAccent),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "This flight is digitally signed and locked. To make edits, you must clear the signature below.",
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ListTile(
              title: Text("Date: ${_selectedDate.toString().split(' ')[0]}"),
              trailing: const Icon(Icons.calendar_today),
              onTap: _isLocked
                  ? null
                  : () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (date != null) setState(() => _selectedDate = date);
                    },
            ),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: TextFormField(
                      controller: _tailController,
                      readOnly: _isLocked,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [UpperCaseTextFormatter()],
                      decoration: InputDecoration(
                        labelText: 'Tail Number',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        filled: _isLocked,
                        fillColor: _isLocked ? Colors.white10 : null,
                        suffixIcon: IconButton(
                          icon: const Icon(
                            Icons.cloud_sync,
                            color: Colors.blueAccent,
                          ),
                          tooltip: 'Auto-fill Aircraft Type',
                          onPressed: _isLocked
                              ? null
                              : () async {
                                  final tail = _tailController.text.trim();
                                  if (tail.isEmpty) return;

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Checking RapidAPI Registry...',
                                      ),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );

                                  final details = await AircraftApiService
                                      .fetchAircraftDetails(tail);

                                  if (!context.mounted) return;

                                  if (details != null) {
                                    setState(() {
                                      _typeController.text = details['type']!;
                                      _apiFetchedClass =
                                          details['aircraftClass'];
                                      _apiFetchedEngine = details['engineType'];
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Found: ${details['description']}',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Aircraft not found. Enter manually.',
                                        ),
                                        backgroundColor: Colors.orange,
                                      ),
                                    );
                                  }
                                },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTextField(
                    _typeController,
                    'Aircraft Type',
                    forceUppercase: true,
                  ),
                ),
              ],
            ),
            _buildVisibleRow(
              _buildAirportField(_fromController, 'From'),
              _buildAirportField(_toController, 'To'),
            ),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _buildTextField(
                    _routeController,
                    'Route',
                    forceUppercase: true,
                  ),
                ),
                if (_visibleFields.contains('distance')) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: _buildTextField(
                      _distanceController,
                      'Dist (nm)',
                      isNumber: true,
                    ),
                  ),
                ]
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                "Role",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ),
            InputDecorator(
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                filled: _isLocked,
                fillColor: _isLocked ? Colors.white10 : null,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _loggedRole,
                  isExpanded: true,
                  items: ['PIC', 'SIC', 'Safety Pilot', 'Instructor', 'Student']
                      .map((val) =>
                          DropdownMenuItem(value: val, child: Text(val)))
                      .toList(),
                  onChanged: _isLocked
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() {
                              _loggedRole = val;
                              _calculateAutoFills();
                            });
                          }
                        },
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                "Times & Engine",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ),
            if (_visibleFields.contains('blockTimes')) ...[
              Row(
                children: [
                  Expanded(
                    child: _buildTimePickerField(
                      'Block Out',
                      _blockOutTime,
                      () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: _blockOutTime ??
                              const TimeOfDay(hour: 12, minute: 0),
                          builder: (c, child) => MediaQuery(
                            data: MediaQuery.of(c)
                                .copyWith(alwaysUse24HourFormat: true),
                            child: child!,
                          ),
                        );
                        if (time != null) {
                          setState(() {
                            _blockOutTime = time;
                            _calculateAutoTotal();
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildTimePickerField(
                      'Block In',
                      _blockInTime,
                      () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: _blockInTime ??
                              const TimeOfDay(hour: 13, minute: 0),
                          builder: (c, child) => MediaQuery(
                            data: MediaQuery.of(c)
                                .copyWith(alwaysUse24HourFormat: true),
                            child: child!,
                          ),
                        );
                        if (time != null) {
                          setState(() {
                            _blockInTime = time;
                            _calculateAutoTotal();
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (_visibleFields.contains('hobbs'))
              _buildVisibleRow(
                _buildTextField(
                  _hobbsStartController,
                  'Hobbs Start',
                  isTimeField: true,
                ),
                _buildTextField(
                  _hobbsEndController,
                  'Hobbs End',
                  isTimeField: true,
                ),
              ),
            if (_visibleFields.contains('tach'))
              _buildVisibleRow(
                _buildTextField(
                  _tachStartController,
                  'Tach Start',
                  isTimeField: true,
                ),
                _buildTextField(
                  _tachEndController,
                  'Tach End',
                  isTimeField: true,
                ),
              ),
            _buildVisibleRow(
              _visibleFields.contains('totalTime')
                  ? _buildTextField(
                      _totalTimeController,
                      'Total Time',
                      isTimeField: true,
                    )
                  : null,
              _visibleFields.contains('pic')
                  ? _buildTextField(_picController, 'PIC', isTimeField: true)
                  : null,
            ),
            _buildVisibleRow(
              _visibleFields.contains('crossCountry')
                  ? _buildTextField(_xcController, 'XC', isTimeField: true)
                  : null,
              _visibleFields.contains('sic')
                  ? _buildTextField(_sicController, 'SIC', isTimeField: true)
                  : null,
            ),
            _buildVisibleRow(
              _visibleFields.contains('night')
                  ? _buildTextField(_nightController, 'Night',
                      isTimeField: true)
                  : null,
              _visibleFields.contains('nightXc')
                  ? _buildTextField(
                      _xcNightController,
                      'Night XC',
                      isTimeField: true,
                    )
                  : null,
            ),
            if (_visibleFields.contains('dualGiven') ||
                _visibleFields.contains('dualReceived') ||
                _visibleFields.contains('instructorDetails')) ...[
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  "Training",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
              _buildVisibleRow(
                _visibleFields.contains('dualGiven')
                    ? _buildTextField(
                        _dualGivenController,
                        'Dual Given',
                        isTimeField: true,
                      )
                    : null,
                _visibleFields.contains('dualReceived')
                    ? _buildTextField(
                        _dualReceivedController,
                        'Dual Rcvd',
                        isTimeField: true,
                      )
                    : null,
              ),
              if (showInstructorFields) ...[
                _buildVisibleRow(
                  _buildTextField(_instructorNameController, 'Instructor Name'),
                  _buildTextField(_instructorCertController, 'CFI Number'),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(
                    "Instructor Signature",
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ),
                if (_isLocked) ...[
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Image.file(File(_existingSignaturePath!)),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _existingSignaturePath = null),
                      icon: const Icon(Icons.clear, color: Colors.redAccent),
                      label: const Text(
                        "Clear & Resign",
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ),
                ] else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      color: Colors.white,
                      child: Signature(
                        controller: _sigController,
                        height: 120,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _sigController.clear(),
                      icon: const Icon(Icons.undo),
                      label: const Text("Clear Canvas"),
                    ),
                  ),
                ]
              ],
            ],
            if (_visibleFields.contains('actualInstrument') ||
                _visibleFields.contains('simulatedInstrument') ||
                _visibleFields.contains('simulator')) ...[
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  "Instrument & Sim",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
              _buildVisibleRow(
                _visibleFields.contains('actualInstrument')
                    ? _buildTextField(
                        _actualInstController,
                        'Actual Inst',
                        isTimeField: true,
                      )
                    : null,
                _visibleFields.contains('simulatedInstrument')
                    ? _buildTextField(
                        _simInstController,
                        'Sim Inst (Hood)',
                        isTimeField: true,
                      )
                    : null,
              ),
              if (_visibleFields.contains('simulator')) ...[
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        _simulatorController,
                        'Sim Time',
                        isTimeField: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Sim Type',
                            border: const OutlineInputBorder(),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            filled: _isLocked,
                            fillColor: _isLocked ? Colors.white10 : null,
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedSimType,
                              isExpanded: true,
                              items: ['FFS', 'FTD', 'AATD', 'BATD', 'PCATD']
                                  .map((val) => DropdownMenuItem(
                                      value: val, child: Text(val)))
                                  .toList(),
                              onChanged: _isLocked
                                  ? null
                                  : (val) {
                                      if (val != null) {
                                        setState(() => _selectedSimType = val);
                                      }
                                    },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_visibleFields.contains('approachDetails')) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 16, bottom: 8),
                  child: Text(
                    "Approaches & Holds",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                    ),
                  ),
                ),
                for (int i = 0; i < _approachTypeCtrls.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: _buildTextField(
                            _approachTypeCtrls[i],
                            'Type/Rwy',
                            forceUppercase: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: _buildTextField(
                            _approachDestCtrls[i],
                            'Dest',
                            forceUppercase: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (i == 0)
                          Expanded(
                            flex: 2,
                            child: _buildTextField(
                              _holdsController,
                              'Holds',
                              isNumber: true,
                            ),
                          )
                        else
                          Expanded(
                            flex: 1,
                            child: IconButton(
                              icon: const Icon(
                                Icons.remove_circle,
                                color: Colors.redAccent,
                              ),
                              onPressed: _isLocked
                                  ? null
                                  : () {
                                      setState(() {
                                        _approachTypeCtrls[i].dispose();
                                        _approachDestCtrls[i].dispose();
                                        _approachTypeCtrls.removeAt(i);
                                        _approachDestCtrls.removeAt(i);
                                      });
                                    },
                            ),
                          )
                      ],
                    ),
                  ),
                if (_approachTypeCtrls.length < 3 && !_isLocked)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _approachTypeCtrls.add(TextEditingController());
                          _approachDestCtrls.add(TextEditingController());
                        });
                      },
                      icon: const Icon(Icons.add_circle_outline),
                      label: const Text("Add Approach"),
                    ),
                  ),
              ],
            ],
            if (_visibleFields.contains('takeoffsLandings')) ...[
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  "Landings",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _buildTextField(
                      _dayLdgController,
                      'Day Ldg',
                      isNumber: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _buildTextField(
                      _nightLdgController,
                      'Night Ldg',
                      isNumber: true,
                    ),
                  ),
                  const Spacer(flex: 3),
                ],
              ),
            ],
            if (_visibleFields.contains('flightRule') ||
                _visibleFields.contains('totalDuty')) ...[
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  "Duty Status",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
              if (_visibleFields.contains('flightRule'))
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Flight Rule',
                    border: const OutlineInputBorder(),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    filled: _isLocked,
                    fillColor: _isLocked ? Colors.white10 : null,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedFlightRule,
                      isExpanded: true,
                      items: availableRules
                          .map((val) =>
                              DropdownMenuItem(value: val, child: Text(val)))
                          .toList(),
                      onChanged: _isLocked
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedFlightRule = val;
                                  if (val == 'Part 91') {
                                    _onDutyTime = null;
                                    _offDutyTime = null;
                                    _totalDutyController.text = '';
                                  }
                                });
                              }
                            },
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (_visibleFields.contains('totalDuty') ||
                  _selectedFlightRule != 'Part 91') ...[
                Row(
                  children: [
                    Expanded(
                      child: _buildTimePickerField(
                        'On Duty',
                        _onDutyTime,
                        () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: _onDutyTime ??
                                const TimeOfDay(hour: 8, minute: 0),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (time != null) {
                            setState(() {
                              _onDutyTime = time;
                              _calculateDuty();
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildTimePickerField(
                        'Off Duty',
                        _offDutyTime,
                        () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: _offDutyTime ??
                                const TimeOfDay(hour: 17, minute: 0),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (time != null) {
                            setState(() {
                              _offDutyTime = time;
                              _calculateDuty();
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ),
                _buildTextField(
                  _totalDutyController,
                  'Total Duty (hrs)',
                  isNumber: true,
                ),
              ],
            ],
            if (_visibleFields.contains('remarks')) ...[
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  "Notes",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
              _buildTextField(_remarksController, 'Remarks'),
            ],
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: (_isLocked || _isSaving) ? null : _saveFlight,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    (_isLocked || _isSaving) ? Colors.grey : Colors.blueAccent,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 54),
              ),
              child: _isSaving
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      isEditing ? 'Save Changes' : 'Save Entry',
                      style: const TextStyle(fontSize: 18),
                    ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildTimePickerField(
    String label,
    TimeOfDay? time,
    VoidCallback onTap,
  ) {
    String formattedTime = time != null
        ? '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}Z'
        : 'Select Time';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: _isLocked ? null : onTap,
        borderRadius: BorderRadius.circular(4),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            filled: _isLocked,
            fillColor: _isLocked ? Colors.white10 : null,
          ),
          child: Text(
            formattedTime,
            style: TextStyle(
              fontSize: 16,
              color: time == null ? Colors.grey : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    bool isNumber = false,
    bool isTimeField = false,
    bool forceUppercase = false,
  }) {
    if (isTimeField) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DecimalTimeField(
          label: label,
          controller: controller,
          readOnly: _isLocked,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        controller: controller,
        readOnly: _isLocked,
        keyboardType: isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        textCapitalization: forceUppercase
            ? TextCapitalization.characters
            : TextCapitalization.none,
        inputFormatters: forceUppercase ? [UpperCaseTextFormatter()] : [],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          filled: _isLocked,
          fillColor: _isLocked ? Colors.white10 : null,
        ),
      ),
    );
  }

  Widget _buildAirportField(
    TextEditingController masterController,
    String label,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Autocomplete<Airport>(
        initialValue: TextEditingValue(text: masterController.text),
        optionsBuilder: (val) => val.text.isEmpty
            ? const Iterable<Airport>.empty()
            : AirportDatabase.airports.where(
                (opt) =>
                    opt.code.toLowerCase().contains(val.text.toLowerCase()),
              ),
        displayStringForOption: (opt) => opt.code,
        onSelected: (sel) {
          if (!_isLocked) {
            masterController.text = sel.code;
            _calculateDistance();
          }
        },
        fieldViewBuilder: (c, fieldCtrl, focus, onSub) {
          fieldCtrl.addListener(() {
            if (!_isLocked && masterController.text != fieldCtrl.text) {
              masterController.text = fieldCtrl.text;
              if (masterController.text.length >= 3) _calculateDistance();
            }
          });
          return TextFormField(
            controller: fieldCtrl,
            focusNode: focus,
            readOnly: _isLocked,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [UpperCaseTextFormatter()],
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              filled: _isLocked,
              fillColor: _isLocked ? Colors.white10 : null,
            ),
          );
        },
      ),
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}
