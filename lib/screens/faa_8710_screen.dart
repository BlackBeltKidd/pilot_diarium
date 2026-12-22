import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/flight_time.dart';
import '../core/rating_progress.dart';
import '../database/database_helper.dart';

class Faa8710Screen extends StatefulWidget {
  const Faa8710Screen({super.key});

  @override
  State<Faa8710Screen> createState() => _Faa8710ScreenState();
}

class _Faa8710ScreenState extends State<Faa8710Screen> {
  bool _isLoading = true;
  late Faa8710Summary _summary;
  String _selectedRatingId = 'ir';

  @override
  void initState() {
    super.initState();
    _calculate8710();
  }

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
    final flights = await DatabaseHelper.instance.getAllFlightsRaw();
    final computed = RatingProgressEngine.compute(flights);

    // Auto-pick the most relevant next rating based on total airplane hours
    final totalAirplaneMin = computed.gridMin['Airplanes']?['Total'] ?? 0;
    String defaultRating = 'ppl';
    if (totalAirplaneMin >= 250 * 60) {
      defaultRating = 'atp';
    } else if (totalAirplaneMin >= 90 * 60) {
      defaultRating = 'cpl';
    } else if (totalAirplaneMin >= 40 * 60) {
      defaultRating = 'ir';
    }

    if (!mounted) return;
    setState(() {
      _summary = computed;
      _selectedRatingId = defaultRating;
      _isLoading = false;
    });
  }

  String _fmtMin(int minutes) {
    if (minutes <= 0) return '-';
    return FlightTime.formatTotalDecimal([minutes]);
  }

  String _fmtCount(int count) {
    if (count <= 0) return '-';
    return count.toString();
  }

  // --- PDF EXPORT WITH GRAYED OUT CELLS (EXACT INTEGER MINUTES) ---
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
      'Pwr\nLaunch',
    ];

    pw.Widget pdfCell(String cat, String colId, String text) {
      final valid = _isValid(cat, colId);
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
      final valid = _isValid(cat, colId);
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

    final classHours = _summary.classHoursMin;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'IACRA / FAA Form 8710-1 Summary (Exact-Minute Totals)',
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
                  ...RatingProgressEngine.categories.map((cat) {
                    final m = _summary.gridMin[cat]!;
                    final c = _summary.gridCounts[cat]!;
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
                        pdfCell(cat, 'Total', _fmtMin(m['Total']!)),
                        pdfCell(cat, 'Dual', _fmtMin(m['Dual']!)),
                        pdfCell(cat, 'Solo', _fmtMin(m['Solo']!)),
                        pdfSplitCell(
                          cat,
                          'PIC_SIC',
                          _fmtMin(m['PIC']!),
                          _fmtMin(m['SIC']!),
                        ),
                        pdfCell(cat, 'XC_Dual', _fmtMin(m['XC_Dual']!)),
                        pdfCell(cat, 'XC_Solo', _fmtMin(m['XC_Solo']!)),
                        pdfSplitCell(
                          cat,
                          'XC_PIC_SIC',
                          _fmtMin(m['XC_PIC']!),
                          _fmtMin(m['XC_SIC']!),
                        ),
                        pdfCell(cat, 'Inst', _fmtMin(m['Inst']!)),
                        pdfCell(cat, 'Night_Dual', _fmtMin(m['Night_Dual']!)),
                        pdfCell(cat, 'Night_TOL', _fmtCount(c['Night_TOL']!)),
                        pdfSplitCell(
                          cat,
                          'Night_PIC_SIC',
                          _fmtMin(m['Night_PIC']!),
                          _fmtMin(m['Night_SIC']!),
                        ),
                        pdfSplitCell(
                          cat,
                          'Night_TOL_PIC_SIC',
                          _fmtCount(c['Night_TOL_PIC']!),
                          _fmtCount(c['Night_TOL_SIC']!),
                        ),
                        pdfCell(cat, 'SEL', _fmtMin(m['SEL']!)),
                        pdfCell(cat, 'MEL', _fmtMin(m['MEL']!)),
                        pdfCell(cat, 'SES', _fmtMin(m['SES']!)),
                        pdfCell(cat, 'MES', _fmtMin(m['MES']!)),
                        pdfCell(cat, 'Flights', _fmtCount(c['Flights']!)),
                        pdfCell(cat, 'Aero_Tows', _fmtCount(c['Aero_Tows']!)),
                        pdfCell(
                          cat,
                          'Ground_Launches',
                          _fmtCount(c['Ground_Launches']!),
                        ),
                        pdfCell(
                          cat,
                          'Powered_Launches',
                          _fmtCount(c['Powered_Launches']!),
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
                  'Simulators',
                ],
                data: [
                  [
                    'PIC: ${_fmtMin(classHours['Airplane - SEL PIC']!)}\nSIC: ${_fmtMin(classHours['Airplane - SEL SIC']!)}\nDual: ${_fmtMin(classHours['Airplane - SEL Instruct Rcvd']!)}',
                    'PIC: ${_fmtMin(classHours['Airplane - SES PIC']!)}\nSIC: ${_fmtMin(classHours['Airplane - SES SIC']!)}\nDual: ${_fmtMin(classHours['Airplane - SES Instruct Rcvd']!)}',
                    'PIC: ${_fmtMin(classHours['Airplane - MEL PIC']!)}\nSIC: ${_fmtMin(classHours['Airplane - MEL SIC']!)}\nDual: ${_fmtMin(classHours['Airplane - MEL Instruct Rcvd']!)}',
                    'PIC: ${_fmtMin(classHours['Airplane - MES PIC']!)}\nSIC: ${_fmtMin(classHours['Airplane - MES SIC']!)}\nDual: ${_fmtMin(classHours['Airplane - MES Instruct Rcvd']!)}',
                    'HEL: ${_fmtMin(classHours['Rotorcraft - HEL']!)}\nGYRO: ${_fmtMin(classHours['Rotorcraft - GYRO']!)}\n\nBalloon: ${_fmtMin(classHours['LTA - Balloon']!)}\nAirship: ${_fmtMin(classHours['LTA - Airship']!)}',
                    'FFS ME: ${_fmtMin(classHours['FFS ME']!)}\nFTD ME: ${_fmtMin(classHours['FTD ME']!)}\nATD ME: ${_fmtMin(classHours['ATD ME']!)}\n\nFFS SE: ${_fmtMin(classHours['FFS SE']!)}\nFTD SE: ${_fmtMin(classHours['FTD SE']!)}\nATD SE: ${_fmtMin(classHours['ATD SE']!)}',
                  ],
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

  Widget _buildRatingProgressCard() {
    final activeRating = _summary.ratings.firstWhere(
      (r) => r.id == _selectedRatingId,
      orElse: () => _summary.ratings.first,
    );

    return Card(
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: activeRating.isReady
              ? Colors.green.withValues(alpha: 0.6)
              : Colors.blueAccent.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Part 61 Rating Progress',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (activeRating.isReady
                            ? Colors.green
                            : Colors.blueAccent)
                        .withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    activeRating.isReady
                        ? 'MINIMUMS MET'
                        : '${activeRating.metCount}/${activeRating.items.length} MET',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: activeRating.isReady
                          ? Colors.green
                          : Colors.blueAccent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _summary.ratings.map((r) {
                  final selected = r.id == activeRating.id;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(r.shortLabel),
                      selected: selected,
                      selectedColor: Colors.blueAccent.withValues(alpha: 0.3),
                      onSelected: (_) =>
                          setState(() => _selectedRatingId = r.id),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${activeRating.title} • ${activeRating.farRef}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            ...activeRating.items.map((item) {
              final barColor = item.isMet ? Colors.green : Colors.blueAccent;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            item.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${item.loggedFormatted} / ${item.requiredFormatted} hrs',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: item.isMet ? Colors.green : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: item.progress,
                        minHeight: 7,
                        backgroundColor: Colors.white10,
                        color: barColor,
                      ),
                    ),
                    if (!item.isMet)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '${item.remainingFormatted} hrs remaining (${item.farRef})',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  DataCell _uiCell(String cat, String colId, String text) {
    final valid = _isValid(cat, colId);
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
    String p,
    String s,
  ) {
    final valid = _isValid(cat, colId);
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
        title: const Text('FAA 8710-1 & Ratings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.redAccent),
            tooltip: 'Export Exact Match PDF',
            onPressed: _generatePdf,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildRatingProgressCard(),
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.blueAccent.withValues(alpha: 0.1),
              child: const Text(
                'Aeronautical Experience Grid • Exact-Minute IACRA Match',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                ),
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
                rows: RatingProgressEngine.categories.map((cat) {
                  final m = _summary.gridMin[cat]!;
                  final c = _summary.gridCounts[cat]!;
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          cat,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      _uiCell(cat, 'Total', _fmtMin(m['Total']!)),
                      _uiCell(cat, 'Dual', _fmtMin(m['Dual']!)),
                      _uiCell(cat, 'Solo', _fmtMin(m['Solo']!)),
                      _uiSplitCell(
                        cat,
                        'PIC_SIC',
                        _fmtMin(m['PIC']!),
                        _fmtMin(m['SIC']!),
                      ),
                      _uiCell(cat, 'XC_Dual', _fmtMin(m['XC_Dual']!)),
                      _uiCell(cat, 'XC_Solo', _fmtMin(m['XC_Solo']!)),
                      _uiSplitCell(
                        cat,
                        'XC_PIC_SIC',
                        _fmtMin(m['XC_PIC']!),
                        _fmtMin(m['XC_SIC']!),
                      ),
                      _uiCell(cat, 'Inst', _fmtMin(m['Inst']!)),
                      _uiCell(cat, 'Night_Dual', _fmtMin(m['Night_Dual']!)),
                      _uiCell(cat, 'Night_TOL', _fmtCount(c['Night_TOL']!)),
                      _uiSplitCell(
                        cat,
                        'Night_PIC_SIC',
                        _fmtMin(m['Night_PIC']!),
                        _fmtMin(m['Night_SIC']!),
                      ),
                      _uiSplitCell(
                        cat,
                        'Night_TOL_PIC_SIC',
                        _fmtCount(c['Night_TOL_PIC']!),
                        _fmtCount(c['Night_TOL_SIC']!),
                      ),
                      _uiCell(cat, 'SEL', _fmtMin(m['SEL']!)),
                      _uiCell(cat, 'MEL', _fmtMin(m['MEL']!)),
                      _uiCell(cat, 'SES', _fmtMin(m['SES']!)),
                      _uiCell(cat, 'MES', _fmtMin(m['MES']!)),
                      _uiCell(cat, 'Flights', _fmtCount(c['Flights']!)),
                      _uiCell(cat, 'Aero_Tows', _fmtCount(c['Aero_Tows']!)),
                      _uiCell(
                        cat,
                        'Ground_Launches',
                        _fmtCount(c['Ground_Launches']!),
                      ),
                      _uiCell(
                        cat,
                        'Powered_Launches',
                        _fmtCount(c['Powered_Launches']!),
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
                'Class Hours Breakdown (CFR 61.159)',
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
                children: _summary.classHoursMin.entries
                    .where((e) => e.value > 0)
                    .map((e) {
                  return Chip(
                    label: Text(
                      '${e.key}: ${_fmtMin(e.value)}',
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
