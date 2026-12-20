import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import '../database/database_helper.dart';
import '../data/aircraft_api_service.dart';

class AircraftHangarScreen extends StatefulWidget {
  const AircraftHangarScreen({super.key});

  @override
  State<AircraftHangarScreen> createState() => _AircraftHangarScreenState();
}

class _AircraftHangarScreenState extends State<AircraftHangarScreen> {
  List<Map<String, dynamic>> _tailList = [];
  List<Map<String, dynamic>> _modelList = [];
  bool _isLoading = true;
  bool _isModelView = false;

  // --- Search & Filter Variables ---
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  String _filterClass = 'All';
  String _filterEngine = 'All';
  bool _filterRetractable = false;
  bool _filterTAA = false;
  bool _filterComplex = false;
  bool _filterHP = false;

  bool get _isFilterActive =>
      _filterClass != 'All' ||
      _filterEngine != 'All' ||
      _filterTAA ||
      _filterComplex ||
      _filterHP ||
      _filterRetractable;

  // EXPANDED CLASSES
  final List<String> _aircraftClasses = [
    'ASEL (Airplane Single-Engine Land)',
    'AMEL (Airplane Multi-Engine Land)',
    'ASES (Airplane Single-Engine Sea)',
    'AMES (Airplane Multi-Engine Sea)',
    'Rotorcraft / Helicopter',
    'Rotorcraft / Gyroplane',
    'Glider',
    'Lighter-than-Air / Balloon',
    'Lighter-than-Air / Airship',
    'Powered-Lift',
    'Powered Parachute',
    'Weight-Shift-Control',
    'Simulator'
  ];

  // EXPANDED ENGINE TYPES
  final List<String> _engineTypes = [
    'Piston',
    'Radial',
    'Turboprop',
    'Turbojet / Turbofan',
    'Turboshaft',
    'Electric',
    'None (Glider)'
  ];

  // Specific Simulator Types
  final List<String> _simulatorTypes = [
    'FFS (Full Flight Simulator)',
    'FTD (Flight Training Device)',
    'AATD (Advanced Aviation Training Device)',
    'BATD (Basic Aviation Training Device)',
    'Uncertified Simulator / PC'
  ];

  @override
  void initState() {
    super.initState();
    _loadHangar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHangar() async {
    final tails = await DatabaseHelper.instance.getFullHangar();
    final models = await DatabaseHelper.instance.getAllModels();

    if (!mounted) return;

    setState(() {
      _tailList = tails
          .map((row) => {
                'id': row['id'],
                'type': row['type'],
                'class': row['class'],
                'engineType': row['engineType'],
                'isComplex': row['isComplex'] == 1,
                'isRetractable': row['isRetractable'] == 1,
                'isHighPerf': row['isHighPerf'] == 1,
                'isTAA': row['isTAA'] == 1,
                'isFavorite': row['isFavorite'] == 1,
              })
          .toList();

      _tailList
          .sort((a, b) => a['id'].toString().compareTo(b['id'].toString()));

      _modelList = models
          .map((row) => {
                'modelCode': row['modelCode'],
                'aircraftClass': row['aircraftClass'],
                'engineType': row['engineType'],
                'isComplex': row['isComplex'] == 1,
                'isRetractable': row['isRetractable'] == 1,
                'isHighPerf': row['isHighPerf'] == 1,
              })
          .toList();
      _modelList.sort((a, b) =>
          a['modelCode'].toString().compareTo(b['modelCode'].toString()));

      _isLoading = false;
    });
  }

  List<Map<String, dynamic>> get _filteredTails {
    return _tailList.where((ac) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!ac['id'].toString().toLowerCase().contains(q) &&
            !ac['type'].toString().toLowerCase().contains(q)) {
          return false;
        }
      }
      if (_filterTAA && ac['isTAA'] != true) return false;
      if (_filterComplex && ac['isComplex'] != true) return false;
      if (_filterRetractable && ac['isRetractable'] != true) return false;
      if (_filterHP && ac['isHighPerf'] != true) return false;
      if (_filterEngine != 'All' && ac['engineType'] != _filterEngine) {
        return false;
      }
      if (_filterClass != 'All' && ac['class'] != _filterClass) return false;

      return true;
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredModels {
    return _modelList.where((mod) {
      if (_searchQuery.isNotEmpty) {
        if (!mod['modelCode']
            .toString()
            .toLowerCase()
            .contains(_searchQuery.toLowerCase())) {
          return false;
        }
      }
      if (_filterComplex && mod['isComplex'] != true) return false;
      if (_filterRetractable && mod['isRetractable'] != true) return false;
      if (_filterHP && mod['isHighPerf'] != true) return false;
      if (_filterEngine != 'All' && mod['engineType'] != _filterEngine) {
        return false;
      }
      if (_filterClass != 'All' && mod['aircraftClass'] != _filterClass) {
        return false;
      }
      return true;
    }).toList();
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return StatefulBuilder(builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Filter Hangar",
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheetState(() {
                          _filterClass = 'All';
                          _filterEngine = 'All';
                          _filterTAA = false;
                          _filterComplex = false;
                          _filterRetractable = false;
                          _filterHP = false;
                        });
                        setState(() {});
                      },
                      child: const Text("Clear All"),
                    )
                  ],
                ),
                const Divider(),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilterChip(
                      label: const Text('TAA'),
                      selected: _filterTAA,
                      selectedColor: Colors.purpleAccent.withValues(alpha: 0.3),
                      onSelected: (val) {
                        setSheetState(() => _filterTAA = val);
                        setState(() {});
                      },
                    ),
                    FilterChip(
                      label: const Text('Retractable'),
                      selected: _filterRetractable,
                      selectedColor: Colors.blue.withValues(alpha: 0.3),
                      onSelected: (val) {
                        setSheetState(() => _filterRetractable = val);
                        setState(() {});
                      },
                    ),
                    FilterChip(
                      label: const Text('Complex'),
                      selected: _filterComplex,
                      selectedColor: Colors.orange.withValues(alpha: 0.3),
                      onSelected: (val) {
                        setSheetState(() => _filterComplex = val);
                        setState(() {});
                      },
                    ),
                    FilterChip(
                      label: const Text('High Perf'),
                      selected: _filterHP,
                      selectedColor: Colors.redAccent.withValues(alpha: 0.3),
                      onSelected: (val) {
                        setSheetState(() => _filterHP = val);
                        setState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Engine Type',
                    border: OutlineInputBorder(),
                  ),
                  initialValue: _filterEngine,
                  isExpanded: true,
                  items: ['All', ..._engineTypes].map((String e) {
                    return DropdownMenuItem(
                      value: e,
                      child: Text(e, style: const TextStyle(fontSize: 14)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setSheetState(() => _filterEngine = val);
                      setState(() {});
                    }
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Category / Class',
                    border: OutlineInputBorder(),
                  ),
                  initialValue: _filterClass,
                  isExpanded: true,
                  items: ['All', ..._aircraftClasses].map((String c) {
                    return DropdownMenuItem(
                      value: c,
                      child: Text(c, style: const TextStyle(fontSize: 14)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setSheetState(() => _filterClass = val);
                      setState(() {});
                    }
                  },
                ),
                const SizedBox(height: 30),
              ],
            ),
          );
        });
      },
    );
  }

  Future<void> _deleteAircraft(String tail) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('aircraft', where: 'tailNumber = ?', whereArgs: [tail]);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aircraft Profile Deleted.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      _loadHangar();
    }
  }

  Future<void> _deleteModel(String modelCode) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'aircraft_models',
      where: 'modelCode = ?',
      whereArgs: [modelCode],
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Master Template Deleted.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      _loadHangar();
    }
  }

  Future<bool> _confirmDelete(String tail) async {
    final db = await DatabaseHelper.instance.database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM flights WHERE aircraftId = ?',
            [tail],
          ),
        ) ??
        0;

    if (!mounted) return false;

    return await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Delete Aircraft Profile?'),
              content: Text(
                count > 0
                    ? 'You have $count flights logged in $tail.\n\nDeleting this profile will NOT delete your logged flights, but those flights will lose this custom profile data and revert to basic settings. Are you sure?'
                    : 'Are you sure you want to delete the profile for $tail?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Delete'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<bool> _confirmDeleteModel(String modelCode) async {
    final db = await DatabaseHelper.instance.database;
    final tailCount = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM aircraft WHERE modelCode = ?',
            [modelCode],
          ),
        ) ??
        0;

    if (!mounted) return false;

    if (tailCount > 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Template In Use'),
          content: Text(
            '$tailCount tail number(s) currently use $modelCode.\n\nReassign or delete those tail numbers before deleting this master template.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return false;
    }

    return await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Delete Master Template?'),
              content: Text(
                'Are you sure you want to delete the master template for $modelCode?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Delete'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  void _showAircraftDialog({Map<String, dynamic>? aircraft}) {
    final bool isEditing = aircraft != null;
    final bool isModelMode = _isModelView;

    String initialTail = '';
    String initialType = '';
    if (isEditing) {
      if (isModelMode) {
        initialType = aircraft['modelCode'] ?? '';
      } else {
        initialTail = aircraft['id'] ?? '';
        initialType = aircraft['type'] ?? '';
      }
    }

    final tailController = TextEditingController(text: initialTail);
    final typeController = TextEditingController(text: initialType);
    final apiSearchController = TextEditingController();

    String selectedClass = isEditing &&
            _aircraftClasses
                .contains(aircraft['aircraftClass'] ?? aircraft['class'])
        ? (aircraft['aircraftClass'] ?? aircraft['class'])
        : 'ASEL (Airplane Single-Engine Land)';

    String selectedEngine =
        isEditing && _engineTypes.contains(aircraft['engineType'])
            ? aircraft['engineType']
            : 'Piston';

    String selectedSimType =
        isEditing && _simulatorTypes.contains(aircraft['engineType'])
            ? aircraft['engineType']
            : _simulatorTypes[0];

    bool isComplex = isEditing
        ? (aircraft['isComplex'] == true || aircraft['isComplex'] == 1)
        : false;
    bool isRetractableLocal = isEditing
        ? (aircraft['isRetractable'] == true || aircraft['isRetractable'] == 1)
        : false;
    bool isHighPerf = isEditing
        ? (aircraft['isHighPerf'] == true || aircraft['isHighPerf'] == 1)
        : false;
    bool isTAA = isEditing && !isModelMode
        ? (aircraft['isTAA'] == true || aircraft['isTAA'] == 1)
        : false;
    int existingFavorite = isEditing && !isModelMode
        ? ((aircraft['isFavorite'] == true || aircraft['isFavorite'] == 1)
            ? 1
            : 0)
        : 0;
    bool isFetching = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(
              isEditing
                  ? (isModelMode
                      ? 'Edit Master Template'
                      : 'Edit Specific Airframe')
                  : (isModelMode ? 'Add Master Template' : 'Add Tail Number'),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- TAIL NUMBER MODE UI ---
                    if (!isModelMode) ...[
                      TextField(
                        controller: tailController,
                        decoration: const InputDecoration(
                          labelText: 'Tail Number (N-Number)',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [UpperCaseTextFormatter()],
                        readOnly: isEditing,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: typeController,
                        decoration: const InputDecoration(
                          labelText: 'ICAO Type (e.g., C172)',
                          helperText: 'Must match a Master Template',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [UpperCaseTextFormatter()],
                      ),
                    ],

                    // --- MASTER MODEL MODE UI ---
                    if (isModelMode) ...[
                      TextField(
                        controller: typeController,
                        decoration: const InputDecoration(
                          labelText: 'Model Code (e.g., C172)',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [UpperCaseTextFormatter()],
                        readOnly: isEditing,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "Auto-Fill Template (Optional)",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: apiSearchController,
                        decoration: const InputDecoration(
                          labelText: 'Enter any Tail # of this type',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.search),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [UpperCaseTextFormatter()],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // --- API AUTO-FILL BUTTON ---
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: isFetching
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_sync),
                        label: Text(
                          isFetching
                              ? 'Searching Registry...'
                              : 'Auto-Fill from API',
                        ),
                        onPressed: isFetching
                            ? null
                            : () async {
                                String searchTail = isModelMode
                                    ? apiSearchController.text.trim()
                                    : tailController.text.trim();

                                if (searchTail.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Please enter a Tail Number to search.',
                                      ),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                  return;
                                }

                                setDialogState(() => isFetching = true);
                                final details = await AircraftApiService
                                    .fetchAircraftDetails(searchTail);
                                setDialogState(() => isFetching = false);

                                if (!context.mounted) return;

                                if (details != null) {
                                  setDialogState(() {
                                    if (!isEditing || !isModelMode) {
                                      typeController.text = details['type'] ??
                                          typeController.text;
                                    }
                                    if (_aircraftClasses
                                        .contains(details['aircraftClass'])) {
                                      selectedClass = details['aircraftClass']!;
                                    }
                                    if (_engineTypes
                                        .contains(details['engineType'])) {
                                      selectedEngine = details['engineType']!;
                                    }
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
                                        'Aircraft not found in registry.',
                                      ),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                }
                              },
                      ),
                    ),
                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Category / Class',
                        border: OutlineInputBorder(),
                      ),
                      initialValue: selectedClass,
                      isExpanded: true,
                      items: _aircraftClasses.map((String c) {
                        return DropdownMenuItem(
                          value: c,
                          child: Text(c, style: const TextStyle(fontSize: 14)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedClass = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    if (selectedClass == 'Simulator') ...[
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: 'Simulator Type',
                          border: const OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.blueGrey.withValues(alpha: 0.1),
                        ),
                        initialValue: selectedSimType,
                        isExpanded: true,
                        items: _simulatorTypes.map((String s) {
                          return DropdownMenuItem(
                            value: s,
                            child:
                                Text(s, style: const TextStyle(fontSize: 14)),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedSimType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Engine Type',
                          border: OutlineInputBorder(),
                        ),
                        initialValue: selectedEngine,
                        isExpanded: true,
                        items: _engineTypes.map((String e) {
                          return DropdownMenuItem(
                            value: e,
                            child:
                                Text(e, style: const TextStyle(fontSize: 14)),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedEngine = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                    ],

                    Card(
                      elevation: 0,
                      color: Colors.white.withValues(alpha: 0.05),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Colors.white12),
                      ),
                      child: Column(
                        children: [
                          if (!isModelMode) ...[
                            SwitchListTile(
                              title: const Text(
                                'TAA (Technically Advanced Aircraft)',
                              ),
                              value: isTAA,
                              secondary: const Icon(
                                Icons.monitor,
                                color: Colors.purpleAccent,
                              ),
                              onChanged: (val) =>
                                  setDialogState(() => isTAA = val),
                            ),
                            const Divider(
                              height: 1,
                              indent: 56,
                              color: Colors.white12,
                            ),
                          ],
                          SwitchListTile(
                            title: const Text('Retractable Gear'),
                            value: isRetractableLocal,
                            secondary: const Icon(
                              Icons.arrow_downward,
                              color: Colors.blueAccent,
                            ),
                            onChanged: (val) =>
                                setDialogState(() => isRetractableLocal = val),
                          ),
                          const Divider(
                            height: 1,
                            indent: 56,
                            color: Colors.white12,
                          ),
                          SwitchListTile(
                            title: const Text('Complex Aircraft'),
                            value: isComplex,
                            secondary: const Icon(
                              Icons.settings_applications,
                              color: Colors.orangeAccent,
                            ),
                            onChanged: (val) =>
                                setDialogState(() => isComplex = val),
                          ),
                          const Divider(
                            height: 1,
                            indent: 56,
                            color: Colors.white12,
                          ),
                          SwitchListTile(
                            title: const Text('High Performance'),
                            value: isHighPerf,
                            secondary: const Icon(
                              Icons.speed,
                              color: Colors.redAccent,
                            ),
                            onChanged: (val) =>
                                setDialogState(() => isHighPerf = val),
                          ),
                        ],
                      ),
                    ),

                    if (isEditing && isModelMode)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          "Note: Model changes instantly update ALL aircraft of this type.",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              if (isEditing)
                TextButton.icon(
                  icon: const Icon(
                    Icons.delete,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  label: const Text(
                    'Delete',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onPressed: () async {
                    if (isModelMode) {
                      final confirm =
                          await _confirmDeleteModel(aircraft['modelCode']);
                      if (confirm) {
                        await _deleteModel(aircraft['modelCode']);
                        if (context.mounted) Navigator.pop(context);
                      }
                    } else {
                      final confirm = await _confirmDelete(aircraft['id']);
                      if (confirm) {
                        await _deleteAircraft(aircraft['id']);
                        if (context.mounted) Navigator.pop(context);
                      }
                    }
                  },
                )
              else
                const SizedBox.shrink(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: isFetching
                        ? null
                        : () async {
                            final String finalEngineData =
                                (selectedClass == 'Simulator')
                                    ? selectedSimType
                                    : selectedEngine;

                            if (isModelMode) {
                              final cleanModel =
                                  typeController.text.trim().toUpperCase();
                              if (cleanModel.isEmpty) return;

                              await DatabaseHelper.instance
                                  .insertOrUpdateModel({
                                'modelCode': cleanModel,
                                'aircraftClass': selectedClass,
                                'engineType': finalEngineData,
                                'isComplex': isComplex ? 1 : 0,
                                'isRetractable': isRetractableLocal ? 1 : 0,
                                'isHighPerf': isHighPerf ? 1 : 0,
                              });

                              final db = await DatabaseHelper.instance.database;
                              await db.update(
                                'flights',
                                {
                                  'aircraftClass': selectedClass,
                                  'engineType': finalEngineData,
                                  'isComplex': isComplex ? 1 : 0,
                                  'isRetractable': isRetractableLocal ? 1 : 0,
                                  'isHighPerformance': isHighPerf ? 1 : 0,
                                },
                                where: 'UPPER(aircraftType) = ?',
                                whereArgs: [cleanModel],
                              );

                              await DatabaseHelper.instance.syncModelsToCloud();
                            } else {
                              final cleanTail =
                                  tailController.text.trim().toUpperCase();
                              if (cleanTail.isEmpty) return;
                              final cleanType = typeController.text
                                      .trim()
                                      .isEmpty
                                  ? 'UNKNOWN'
                                  : typeController.text.trim().toUpperCase();

                              if (isEditing) {
                                await _updateAircraftHistory(
                                  oldTail: aircraft['id'],
                                  newTail: cleanTail,
                                  newType: cleanType,
                                  newClass: selectedClass,
                                  newEngine: finalEngineData,
                                  isComplex: isComplex,
                                  isRetractable: isRetractableLocal,
                                  isHighPerf: isHighPerf,
                                  isTAA: isTAA,
                                  isFavorite: existingFavorite,
                                );
                              } else {
                                await _addNewAircraft(
                                  tail: cleanTail,
                                  type: cleanType,
                                  aClass: selectedClass,
                                  engine: finalEngineData,
                                  isComplex: isComplex,
                                  isRetractable: isRetractableLocal,
                                  isHighPerf: isHighPerf,
                                  isTAA: isTAA,
                                );
                              }
                            }
                            if (context.mounted) Navigator.pop(context);
                            _loadHangar();
                          },
                    child: Text(isEditing ? 'Save' : 'Add'),
                  ),
                ],
              ),
            ],
          );
        });
      },
    ).then((_) {
      tailController.dispose();
      typeController.dispose();
      apiSearchController.dispose();
    });
  }

  Future<void> _addNewAircraft({
    required String tail,
    required String type,
    required String aClass,
    required String engine,
    required bool isComplex,
    required bool isRetractable,
    required bool isHighPerf,
    required bool isTAA,
  }) async {
    setState(() => _isLoading = true);

    await DatabaseHelper.instance.insertOrUpdateModel({
      'modelCode': type,
      'aircraftClass': aClass,
      'engineType': engine,
      'isComplex': isComplex ? 1 : 0,
      'isRetractable': isRetractable ? 1 : 0,
      'isHighPerf': isHighPerf ? 1 : 0,
    });

    await DatabaseHelper.instance.insertOrUpdateTail({
      'tailNumber': tail,
      'modelCode': type,
      'isTAA': isTAA ? 1 : 0,
      'isFavorite': 0,
    });

    await DatabaseHelper.instance.pushLocalFlightsToCloud();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aircraft Profile Added!')),
      );
    }
    _searchController.clear();
    _searchQuery = '';
    _loadHangar();
  }

  Future<void> _updateAircraftHistory({
    required String oldTail,
    required String newTail,
    required String newType,
    required String newClass,
    required String newEngine,
    required bool isComplex,
    required bool isRetractable,
    required bool isHighPerf,
    required bool isTAA,
    required int isFavorite,
  }) async {
    setState(() => _isLoading = true);
    final db = await DatabaseHelper.instance.database;

    await db.update(
      'flights',
      {
        'aircraftId': newTail,
        'aircraftType': newType,
        'aircraftClass': newClass,
        'engineType': newEngine,
        'isComplex': isComplex ? 1 : 0,
        'isRetractable': isRetractable ? 1 : 0,
        'isHighPerformance': isHighPerf ? 1 : 0,
        'isTAA': isTAA ? 1 : 0,
      },
      where: 'aircraftId = ?',
      whereArgs: [oldTail],
    );

    await DatabaseHelper.instance.insertOrUpdateModel({
      'modelCode': newType,
      'aircraftClass': newClass,
      'engineType': newEngine,
      'isComplex': isComplex ? 1 : 0,
      'isRetractable': isRetractable ? 1 : 0,
      'isHighPerf': isHighPerf ? 1 : 0,
    });

    await DatabaseHelper.instance.insertOrUpdateTail({
      'tailNumber': newTail,
      'modelCode': newType,
      'isTAA': isTAA ? 1 : 0,
      'isFavorite': isFavorite,
    });

    if (oldTail != newTail) {
      await db.delete(
        'aircraft',
        where: 'tailNumber = ?',
        whereArgs: [oldTail],
      );
    }

    await DatabaseHelper.instance.pushLocalFlightsToCloud();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Aircraft Hangar Updated!')),
    );
    _searchController.clear();
    _searchQuery = '';
    _loadHangar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("My Aircraft Hangar"),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: Colors.blueAccent),
            tooltip: 'Add Aircraft',
            onPressed: () => _showAircraftDialog(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // --- MODE TOGGLE BUTTON ---
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Tail Numbers'),
                          icon: Icon(Icons.airlines),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Master Models'),
                          icon: Icon(Icons.connecting_airports),
                        ),
                      ],
                      selected: {_isModelView},
                      onSelectionChanged: (Set<bool> newSelection) {
                        setState(() {
                          _isModelView = newSelection.first;
                        });
                      },
                    ),
                  ),
                ),

                // --- SEARCH & FILTER ROW ---
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            labelText: _isModelView
                                ? 'Search Models...'
                                : 'Search Tail Numbers...',
                            prefixIcon: const Icon(Icons.search),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: Colors.white10,
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (value) {
                            setState(() => _searchQuery = value);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: _isFilterActive
                              ? Colors.blueAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isFilterActive
                                ? Colors.blueAccent
                                : Colors.grey,
                          ),
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.tune,
                            color: _isFilterActive
                                ? Colors.white
                                : Colors.blueAccent,
                          ),
                          tooltip: 'Filter Options',
                          onPressed: _showFilterSheet,
                        ),
                      )
                    ],
                  ),
                ),

                // --- DYNAMIC LIST ---
                Expanded(
                  child: _isModelView
                      ? (_filteredModels.isEmpty
                          ? const Center(
                              child: Text("No models match your search."),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 20),
                              itemCount: _filteredModels.length,
                              itemBuilder: (context, index) {
                                final mod = _filteredModels[index];
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      backgroundColor: Colors.indigo,
                                      child: Icon(
                                        Icons.connecting_airports,
                                        color: Colors.white,
                                      ),
                                    ),
                                    title: Text(
                                      mod['modelCode'],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                      ),
                                    ),
                                    subtitle: Text(
                                      "${mod['aircraftClass']}  •  ${mod['engineType']}",
                                    ),
                                    trailing: const Icon(
                                      Icons.edit,
                                      color: Colors.grey,
                                    ),
                                    onTap: () =>
                                        _showAircraftDialog(aircraft: mod),
                                  ),
                                );
                              },
                            ))
                      : (_filteredTails.isEmpty
                          ? const Center(
                              child: Text(
                                "No aircraft match your search/filters.",
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 20),
                              itemCount: _filteredTails.length,
                              itemBuilder: (context, index) {
                                final ac = _filteredTails[index];

                                return Dismissible(
                                  key: Key(ac['id']),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    color: Colors.redAccent,
                                    child: const Icon(
                                      Icons.delete,
                                      color: Colors.white,
                                      size: 30,
                                    ),
                                  ),
                                  confirmDismiss: (direction) async {
                                    return await _confirmDelete(ac['id']);
                                  },
                                  onDismissed: (direction) {
                                    _deleteAircraft(ac['id']);
                                  },
                                  child: Card(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 6,
                                    ),
                                    child: ListTile(
                                      leading: const CircleAvatar(
                                        backgroundColor: Colors.blueAccent,
                                        child: Icon(
                                          Icons.flight,
                                          color: Colors.white,
                                        ),
                                      ),
                                      title: Text(
                                        ac['id'],
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "Type: ${ac['type']}  •  ${ac['engineType']}",
                                          ),
                                          if (ac['isComplex'] ||
                                              ac['isHighPerf'] ||
                                              ac['isTAA'] ||
                                              ac['isRetractable'])
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 6.0,
                                              ),
                                              child: Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  if (ac['isTAA'])
                                                    const _Badge(
                                                      text: 'TAA',
                                                      color:
                                                          Colors.purpleAccent,
                                                    ),
                                                  if (ac['isRetractable'])
                                                    const _Badge(
                                                      text: 'RETRACTABLE',
                                                      color: Colors.blueAccent,
                                                    ),
                                                  if (ac['isComplex'])
                                                    const _Badge(
                                                      text: 'COMPLEX',
                                                      color: Colors.orange,
                                                    ),
                                                  if (ac['isHighPerf'])
                                                    const _Badge(
                                                      text: 'HP',
                                                      color: Colors.redAccent,
                                                    ),
                                                ],
                                              ),
                                            )
                                        ],
                                      ),
                                      trailing: const Icon(
                                        Icons.edit,
                                        color: Colors.grey,
                                      ),
                                      onTap: () =>
                                          _showAircraftDialog(aircraft: ac),
                                    ),
                                  ),
                                );
                              },
                            )),
                ),
              ],
            ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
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
