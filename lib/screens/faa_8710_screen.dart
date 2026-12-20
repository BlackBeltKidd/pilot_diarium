import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../database/database_helper.dart';

class Faa8710Screen extends StatefulWidget {
  const Faa8710Screen({super.key});

  @override
  State<Faa8710Screen> createState() => _Faa8710ScreenState();
}

class _Faa8710ScreenState extends State<Faa8710Screen> {
  bool _isLoading = true;

  // 1. EXACT FAA CATEGORIES (ROWS)
  final List<String> _categories = [
    'Airplanes',
    'Rotorcraft',
    'Powered Lift',
    'Gliders',
    'Lighter than Air',
    'FFS (Simulator)',
    'FTD',
    'ATD',
    'Power-Parachute',
  ];

  late Map<String, Map<String, double>> _grid;

  // Additional 61.159 breakdown
  final Map<String, double> _classHours = {
    'Airplane - SEL PIC': 0,
    'Airplane - SES PIC': 0,
    'Airplane - MEL PIC': 0,
    'Airplane - MES PIC': 0,
    'Airplane - SEL SIC': 0,
    'Airplane - SES SIC': 0,
    'Airplane - MEL SIC': 0,
    'Airplane - MES SIC': 0,
    'Airplane - SEL Instruct Rcvd': 0,
    'Airplane - SES Instruct Rcvd': 0,
    'Airplane - MEL Instruct Rcvd': 0,
    'Airplane - MES Instruct Rcvd': 0,
    'Rotorcraft - HEL': 0,
    'Rotorcraft - GYRO': 0,
    'LTA - Balloon': 0,
    'LTA - Airship': 0,
    'FFS ME': 0,
    'FTD ME': 0,
    'ATD ME': 0,
    'FFS SE': 0,
    'FTD SE': 0,
    'ATD SE': 0,
  };

  @override
  void initState() {
    super.initState();
    _grid = {for (var c in _categories) c: _emptyStats()};
    _calculate8710();
  }

  // EXACT FAA CONDITIONS (COLUMNS)
  static Map<String, double> _emptyStats() => {
        'Total': 0,
        'Dual': 0,
        'Solo': 0,
        'PIC': 0,
        'SIC': 0,
        'XC_Dual': 0,
        'XC_Solo': 0,
        'XC_PIC': 0,
        'XC_SIC': 0,
        'Inst': 0,
        'Night_Dual': 0,
        'Night_TOL': 0,
        'Night_PIC': 0,
        'Night_SIC': 0,
        'Night_TOL_PIC': 0,
        'Night_TOL_SIC': 0,
        'SEL': 0,
        'MEL': 0,
        'SES': 0,
        'MES': 0,
        'Flights': 0,
        'Aero_Tows': 0,
        'Ground_Launches': 0,
        'Powered_Launches': 0,
      };

  void _add(String cat, String stat, double val) {
    if (val > 0 && _grid[cat] != null) {
      _grid[cat]![stat] = _grid[cat]![stat]! + val;
    }
  }

  // --- THE INVALID CELL LOGIC ---
  bool _isValid(String cat, String colId) {
    if (cat == 'FFS (Simulator)' || cat == 'FTD' || cat == 'ATD') {
      if (!['Total', 'Dual', 'Inst'].contains(colId)) {
        return false;
      }
    }
    if (['SEL', 'MEL', 'SES', 'MES'].contains(colId)) {
      if (cat != 'Airplanes') {
        return false;
      }
    }
    if (['Aero_Tows', 'Ground_Launches', 'Powered_Launches'].contains(colId)) {
      if (cat != 'Gliders') {
        return false;
      }
    }
    return true;
  }

  Future<void> _calculate8710() async {
    _grid = {for (var c in _categories) c: _emptyStats()};
    for (final key in _classHours.keys) {
      _classHours[key] = 0;
    }

    final flights = await DatabaseHelper.instance.getAllFlightsRaw();

    for (var f in flights) {
      String acClass = (f['aircraftClass']?.toString() ?? '').toLowerCase();
      String acType = (f['aircraftType']?.toString() ?? '').toLowerCase();

      String cat = 'Airplanes';
      if (acClass.contains('rotor') ||
          acClass.contains('heli') ||
          acClass.contains('gyro')) {
        cat = 'Rotorcraft';
      } else if (acClass.contains('powered-lift') ||
          acClass.contains('powered lift')) {
        cat = 'Powered Lift';
      } else if (acClass.contains('glider')) {
        cat = 'Gliders';
      } else if (acClass.contains('lighter') ||
          acClass.contains('balloon') ||
          acClass.contains('airship')) {
        cat = 'Lighter than Air';
      } else if (acClass.contains('parachute') || acClass.contains('weight')) {
        cat = 'Power-Parachute';
      }

      double total = _parse(f['totalTime']);
      double dual = _parse(f['dualReceived']);
      double solo = _parse(f['solo']);
      double pic = _parse(f['pic']);
      double sic = _parse(f['sic']);
      double xc = _parse(f['crossCountry']);
      double inst =
          _parse(f['actualInstrument']) + _parse(f['simulatedInstrument']);
      double night = _parse(f['night']);
      double sim = _parse(f['simulator']);
      double nightTols =
          _parse(f['nightTakeoffs']) + _parse(f['nightLandings']);

      bool isAMEL = acClass.contains('multi') && acClass.contains('land');
      bool isASEL = acClass.contains('single') && acClass.contains('land');
      bool isAMES = acClass.contains('multi') && acClass.contains('sea');
      bool isASES = acClass.contains('single') && acClass.contains('sea');

      final bool isSimFlight = sim > 0 || acClass.contains('sim');

      if (!isSimFlight) {
        if (total > 0) {
          _add(cat, 'Total', total);
          _add(cat, 'Dual', dual);
          _add(cat, 'Solo', solo);
          _add(cat, 'PIC', pic);
          _add(cat, 'SIC', sic);
          _add(cat, 'Inst', inst);
          _add(cat, 'Flights', 1.0);

          if (cat == 'Airplanes') {
            if (isASEL) {
              _add(cat, 'SEL', total);
            }
            if (isAMEL) {
              _add(cat, 'MEL', total);
            }
            if (isASES) {
              _add(cat, 'SES', total);
            }
            if (isAMES) {
              _add(cat, 'MES', total);
            }
          }
        }

        if (xc > 0) {
          if (dual > 0) {
            _add(cat, 'XC_Dual', math.min(xc, dual));
          }
          if (solo > 0) {
            _add(cat, 'XC_Solo', math.min(xc, solo));
          }
          if (pic > 0) {
            _add(cat, 'XC_PIC', math.min(xc, pic));
          }
          if (sic > 0) {
            _add(cat, 'XC_SIC', math.min(xc, sic));
          }
        }

        if (night > 0) {
          if (dual > 0) {
            _add(cat, 'Night_Dual', math.min(night, dual));
          }
          if (pic > 0) {
            _add(cat, 'Night_PIC', math.min(night, pic));
          }
          if (sic > 0) {
            _add(cat, 'Night_SIC', math.min(night, sic));
          }
        }

        if (nightTols > 0) {
          _add(cat, 'Night_TOL', nightTols);
          if (pic > 0) {
            _add(cat, 'Night_TOL_PIC', nightTols);
          }
          if (sic > 0) {
            _add(cat, 'Night_TOL_SIC', nightTols);
          }
        }

        if (isASEL) {
          _classHours['Airplane - SEL PIC'] =
              _classHours['Airplane - SEL PIC']! + pic;
          _classHours['Airplane - SEL SIC'] =
              _classHours['Airplane - SEL SIC']! + sic;
          _classHours['Airplane - SEL Instruct Rcvd'] =
              _classHours['Airplane - SEL Instruct Rcvd']! + dual;
        } else if (isAMEL) {
          _classHours['Airplane - MEL PIC'] =
              _classHours['Airplane - MEL PIC']! + pic;
          _classHours['Airplane - MEL SIC'] =
              _classHours['Airplane - MEL SIC']! + sic;
          _classHours['Airplane - MEL Instruct Rcvd'] =
              _classHours['Airplane - MEL Instruct Rcvd']! + dual;
        } else if (isASES) {
          _classHours['Airplane - SES PIC'] =
              _classHours['Airplane - SES PIC']! + pic;
          _classHours['Airplane - SES SIC'] =
              _classHours['Airplane - SES SIC']! + sic;
          _classHours['Airplane - SES Instruct Rcvd'] =
              _classHours['Airplane - SES Instruct Rcvd']! + dual;
        } else if (isAMES) {
          _classHours['Airplane - MES PIC'] =
              _classHours['Airplane - MES PIC']! + pic;
          _classHours['Airplane - MES SIC'] =
              _classHours['Airplane - MES SIC']! + sic;
          _classHours['Airplane - MES Instruct Rcvd'] =
              _classHours['Airplane - MES Instruct Rcvd']! + dual;
        }

        if (acClass.contains('heli')) {
          _classHours['Rotorcraft - HEL'] =
              _classHours['Rotorcraft - HEL']! + total;
        }
        if (acClass.contains('gyro')) {
          _classHours['Rotorcraft - GYRO'] =
              _classHours['Rotorcraft - GYRO']! + total;
        }
        if (acClass.contains('balloon')) {
          _classHours['LTA - Balloon'] = _classHours['LTA - Balloon']! + total;
        }
        if (acClass.contains('airship')) {
          _classHours['LTA - Airship'] = _classHours['LTA - Airship']! + total;
        }
      } else {
        final double simHours = sim > 0 ? sim : total;
        if (simHours > 0) {
          String simType = (f['simulatorType']?.toString() ?? '').toLowerCase();
          String simCat = 'FFS (Simulator)';
          if (simType.contains('atd') ||
              simType.contains('batd') ||
              simType.contains('aatd') ||
              simType.contains('pcatd')) {
            simCat = 'ATD';
          } else if (simType.contains('ftd')) {
            simCat = 'FTD';
          }

          _add(simCat, 'Total', simHours);
          _add(simCat, 'Dual', dual > 0 ? dual : simHours);
          _add(simCat, 'Inst', inst > 0 ? inst : simHours);

          final bool isSimMulti = isAMEL ||
              isAMES ||
              simType.contains('multi') ||
              acType.contains('multi');
          final bool isSimSingle = isASEL ||
              isASES ||
              simType.contains('single') ||
              acType.contains('single');

          if (simCat == 'ATD') {
            if (isSimMulti) {
              _classHours['ATD ME'] = _classHours['ATD ME']! + simHours;
            } else if (isSimSingle) {
              _classHours['ATD SE'] = _classHours['ATD SE']! + simHours;
            }
          } else if (simCat == 'FTD') {
            if (isSimMulti) {
              _classHours['FTD ME'] = _classHours['FTD ME']! + simHours;
            } else if (isSimSingle) {
              _classHours['FTD SE'] = _classHours['FTD SE']! + simHours;
            }
          } else {
            if (isSimMulti) {
              _classHours['FFS ME'] = _classHours['FFS ME']! + simHours;
            } else if (isSimSingle) {
              _classHours['FFS SE'] = _classHours['FFS SE']! + simHours;
            }
          }
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  double _parse(dynamic val) => double.tryParse(val?.toString() ?? '0') ?? 0.0;

  String _fmt(double val) {
    if (val == 0) return '-';
    if (val == val.toInt()) return val.toStringAsFixed(0);
    return val.toStringAsFixed(1);
  }

  // --- PDF EXPORT WITH GRAYED OUT CELLS ---
  Future<void> _generatePdf() async {
    final pdf = pw.Document();

    final mainHeaders = [
      'Category',
      'Total',
      'Instr\nReceived',
      'Solo',
      'PIC and SIC',
      'XC\nInstr',
      'XC\nSolo',
      'XC\nPIC/SIC',
      'Inst.',
      'Night\nInstr',
      'Night\nTOL',
      'Night\nPIC/SIC',
      'N-TOL\nPIC/SIC',
      'SEL',
      'MEL',
      'SES',
      'MES',
      'Flights',
      'Aero\nTows',
      'Grnd\nLaunch',
      'Pwr\nLaunch'
    ];

    pw.Widget pdfCell(String cat, String colId, String text) {
      bool valid = _isValid(cat, colId);
      return pw.Container(
        color: valid ? null : PdfColors.grey400,
        padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 2),
        alignment: pw.Alignment.center,
        child: valid
            ? pw.Text(text, style: const pw.TextStyle(fontSize: 7))
            : pw.SizedBox(),
      );
    }

    pw.Widget pdfSplitCell(String cat, String colId, String pic, String sic) {
      bool valid = _isValid(cat, colId);
      return pw.Container(
        color: valid ? null : PdfColors.grey400,
        padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 2),
        alignment: pw.Alignment.center,
        child: valid && (pic != '-' || sic != '-')
            ? pw.Text(
                'PIC: $pic\nSIC: $sic',
                style: const pw.TextStyle(fontSize: 7),
              )
            : pw.SizedBox(),
      );
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'IACRA / FAA Form 8710-1 Summary',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Table(
                border:
                    pw.TableBorder.all(color: PdfColors.grey500, width: 0.5),
                columnWidths: {
                  0: const pw.FlexColumnWidth(2.0),
                },
                children: [
                  pw.TableRow(
                    decoration:
                        const pw.BoxDecoration(color: PdfColors.blue800),
                    children: mainHeaders
                        .map(
                          (h) => pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 2,
                            ),
                            alignment: pw.Alignment.center,
                            child: pw.Text(
                              h,
                              style: pw.TextStyle(
                                fontSize: 6.5,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.white,
                              ),
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  ..._categories.map((cat) {
                    final r = _grid[cat]!;
                    return pw.TableRow(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            vertical: 3,
                            horizontal: 4,
                          ),
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Text(
                            cat,
                            style: pw.TextStyle(
                              fontSize: 7,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pdfCell(cat, 'Total', _fmt(r['Total']!)),
                        pdfCell(cat, 'Dual', _fmt(r['Dual']!)),
                        pdfCell(cat, 'Solo', _fmt(r['Solo']!)),
                        pdfSplitCell(
                          cat,
                          'PIC_SIC',
                          _fmt(r['PIC']!),
                          _fmt(r['SIC']!),
                        ),
                        pdfCell(cat, 'XC_Dual', _fmt(r['XC_Dual']!)),
                        pdfCell(cat, 'XC_Solo', _fmt(r['XC_Solo']!)),
                        pdfSplitCell(
                          cat,
                          'XC_PIC_SIC',
                          _fmt(r['XC_PIC']!),
                          _fmt(r['XC_SIC']!),
                        ),
                        pdfCell(cat, 'Inst', _fmt(r['Inst']!)),
                        pdfCell(cat, 'Night_Dual', _fmt(r['Night_Dual']!)),
                        pdfCell(cat, 'Night_TOL', _fmt(r['Night_TOL']!)),
                        pdfSplitCell(
                          cat,
                          'Night_PIC_SIC',
                          _fmt(r['Night_PIC']!),
                          _fmt(r['Night_SIC']!),
                        ),
                        pdfSplitCell(
                          cat,
                          'Night_TOL_PIC_SIC',
                          _fmt(r['Night_TOL_PIC']!),
                          _fmt(r['Night_TOL_SIC']!),
                        ),
                        pdfCell(cat, 'SEL', _fmt(r['SEL']!)),
                        pdfCell(cat, 'MEL', _fmt(r['MEL']!)),
                        pdfCell(cat, 'SES', _fmt(r['SES']!)),
                        pdfCell(cat, 'MES', _fmt(r['MES']!)),
                        pdfCell(cat, 'Flights', _fmt(r['Flights']!)),
                        pdfCell(cat, 'Aero_Tows', _fmt(r['Aero_Tows']!)),
                        pdfCell(
                          cat,
                          'Ground_Launches',
                          _fmt(r['Ground_Launches']!),
                        ),
                        pdfCell(
                          cat,
                          'Powered_Launches',
                          _fmt(r['Powered_Launches']!),
                        ),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 16),
              pw.Text(
                'CLASS HOURS (CFR 61.159)',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: [
                  'Airplane - SEL',
                  'Airplane - SES',
                  'Airplane - MEL',
                  'Airplane - MES',
                  'Rotorcraft / LTA',
                  'Simulators'
                ],
                data: [
                  [
                    'PIC: ${_fmt(_classHours['Airplane - SEL PIC']!)}\nSIC: ${_fmt(_classHours['Airplane - SEL SIC']!)}\nDual: ${_fmt(_classHours['Airplane - SEL Instruct Rcvd']!)}',
                    'PIC: ${_fmt(_classHours['Airplane - SES PIC']!)}\nSIC: ${_fmt(_classHours['Airplane - SES SIC']!)}\nDual: ${_fmt(_classHours['Airplane - SES Instruct Rcvd']!)}',
                    'PIC: ${_fmt(_classHours['Airplane - MEL PIC']!)}\nSIC: ${_fmt(_classHours['Airplane - MEL SIC']!)}\nDual: ${_fmt(_classHours['Airplane - MEL Instruct Rcvd']!)}',
                    'PIC: ${_fmt(_classHours['Airplane - MES PIC']!)}\nSIC: ${_fmt(_classHours['Airplane - MES SIC']!)}\nDual: ${_fmt(_classHours['Airplane - MES Instruct Rcvd']!)}',
                    'HEL: ${_fmt(_classHours['Rotorcraft - HEL']!)}\nGYRO: ${_fmt(_classHours['Rotorcraft - GYRO']!)}\n\nBalloon: ${_fmt(_classHours['LTA - Balloon']!)}\nAirship: ${_fmt(_classHours['LTA - Airship']!)}',
                    'FFS ME: ${_fmt(_classHours['FFS ME']!)}\nFTD ME: ${_fmt(_classHours['FTD ME']!)}\nATD ME: ${_fmt(_classHours['ATD ME']!)}\n\nFFS SE: ${_fmt(_classHours['FFS SE']!)}\nFTD SE: ${_fmt(_classHours['FTD SE']!)}\nATD SE: ${_fmt(_classHours['ATD SE']!)}'
                  ]
                ],
                headerStyle: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
                cellStyle: const pw.TextStyle(fontSize: 8),
                cellPadding: const pw.EdgeInsets.all(4),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey600),
                cellAlignment: pw.Alignment.topLeft,
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'FAA_8710_Summary.pdf',
    );
  }

  // --- UI HELPER FOR CELLS ---
  DataCell _uiCell(String cat, String colId, String text) {
    bool valid = _isValid(cat, colId);
    if (!valid) {
      return DataCell(
        Container(
          color: Colors.white12,
          alignment: Alignment.center,
          child: const Text(
            '///',
            style: TextStyle(color: Colors.white24, fontSize: 10),
          ),
        ),
      );
    }
    return DataCell(
      Text(text, style: const TextStyle(color: Colors.white70, fontSize: 13)),
    );
  }

  DataCell _uiSplitCell(
    String cat,
    String colId,
    String picKey,
    String sicKey,
  ) {
    bool valid = _isValid(cat, colId);
    if (!valid) {
      return DataCell(
        Container(
          color: Colors.white12,
          alignment: Alignment.center,
          child: const Text(
            '///',
            style: TextStyle(color: Colors.white24, fontSize: 10),
          ),
        ),
      );
    }

    String p = _fmt(_grid[cat]![picKey]!);
    String s = _fmt(_grid[cat]![sicKey]!);
    if (p == '-' && s == '-') return const DataCell(Text('-'));

    return DataCell(
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PIC: $p',
            style: const TextStyle(
              color: Colors.blueAccent,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
          Text(
            'SIC: $s',
            style: const TextStyle(
              color: Colors.orangeAccent,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('FAA 8710-1 Summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.redAccent),
            tooltip: 'Export Exact Match PDF',
            onPressed: _generatePdf,
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.blueAccent.withValues(alpha: 0.1),
              child: const Text(
                "Aeronautical Experience Grid - Exact match for IACRA",
                style: TextStyle(color: Colors.white70),
              ),
            ),

            // MAIN GRID
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  Colors.blueAccent.withValues(alpha: 0.2),
                ),
                dataRowMinHeight: 40,
                dataRowMaxHeight: 60,
                columnSpacing: 16,
                columns: const [
                  DataColumn(
                    label: Text(
                      'Category',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Instr\nRcvd',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Solo',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'PIC & SIC',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'XC\nInstr',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'XC\nSolo',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'XC\nPIC & SIC',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Inst.',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Night\nInstr',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Night\nTOL',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Night\nPIC & SIC',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'N-TOL\nPIC & SIC',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'SEL',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.yellowAccent,
                      ),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'MEL',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.yellowAccent,
                      ),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'SES',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.yellowAccent,
                      ),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'MES',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.yellowAccent,
                      ),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Flights',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Aero\nTows',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Grnd\nLaunch',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(
                      'Pwr\nLaunch',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    numeric: true,
                  ),
                ],
                rows: _categories.map((cat) {
                  final r = _grid[cat]!;
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          cat,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      _uiCell(cat, 'Total', _fmt(r['Total']!)),
                      _uiCell(cat, 'Dual', _fmt(r['Dual']!)),
                      _uiCell(cat, 'Solo', _fmt(r['Solo']!)),
                      _uiSplitCell(cat, 'PIC_SIC', 'PIC', 'SIC'),
                      _uiCell(cat, 'XC_Dual', _fmt(r['XC_Dual']!)),
                      _uiCell(cat, 'XC_Solo', _fmt(r['XC_Solo']!)),
                      _uiSplitCell(cat, 'XC_PIC_SIC', 'XC_PIC', 'XC_SIC'),
                      _uiCell(cat, 'Inst', _fmt(r['Inst']!)),
                      _uiCell(cat, 'Night_Dual', _fmt(r['Night_Dual']!)),
                      _uiCell(cat, 'Night_TOL', _fmt(r['Night_TOL']!)),
                      _uiSplitCell(
                        cat,
                        'Night_PIC_SIC',
                        'Night_PIC',
                        'Night_SIC',
                      ),
                      _uiSplitCell(
                        cat,
                        'Night_TOL_PIC_SIC',
                        'Night_TOL_PIC',
                        'Night_TOL_SIC',
                      ),
                      _uiCell(cat, 'SEL', _fmt(r['SEL']!)),
                      _uiCell(cat, 'MEL', _fmt(r['MEL']!)),
                      _uiCell(cat, 'SES', _fmt(r['SES']!)),
                      _uiCell(cat, 'MES', _fmt(r['MES']!)),
                      _uiCell(cat, 'Flights', _fmt(r['Flights']!)),
                      _uiCell(cat, 'Aero_Tows', _fmt(r['Aero_Tows']!)),
                      _uiCell(
                        cat,
                        'Ground_Launches',
                        _fmt(r['Ground_Launches']!),
                      ),
                      _uiCell(
                        cat,
                        'Powered_Launches',
                        _fmt(r['Powered_Launches']!),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.orangeAccent.withValues(alpha: 0.1),
              child: const Text(
                "Class Hours Breakdown (CFR 61.159)",
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                children:
                    _classHours.entries.where((e) => e.value > 0).map((e) {
                  return Chip(
                    label: Text(
                      '${e.key}: ${_fmt(e.value)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    backgroundColor: Colors.white10,
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
