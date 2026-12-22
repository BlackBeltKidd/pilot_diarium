import 'dart:async';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../core/flight_time.dart';
import '../importers/track_log_parser.dart';

class TrackReplayScreen extends StatefulWidget {
  final String title;
  final String sourceFormat;
  final double distanceNm;
  final double maxAltitudeFt;
  final double maxSpeedKt;
  final int durationMin;
  final String? warningNote;
  final List<TrackPoint> points;

  const TrackReplayScreen({
    super.key,
    required this.title,
    required this.sourceFormat,
    required this.distanceNm,
    required this.maxAltitudeFt,
    required this.maxSpeedKt,
    required this.durationMin,
    this.warningNote,
    required this.points,
  });

  @override
  State<TrackReplayScreen> createState() => _TrackReplayScreenState();
}

class _TrackReplayScreenState extends State<TrackReplayScreen> {
  int _currentIndex = 0;
  bool _isPlaying = false;
  int _speedMultiplier = 10;
  Timer? _playbackTimer;

  @override
  void dispose() {
    _playbackTimer?.cancel();
    super.dispose();
  }

  void _togglePlayback() {
    if (widget.points.length < 2) return;

    if (_isPlaying) {
      _playbackTimer?.cancel();
      setState(() => _isPlaying = false);
      return;
    }

    if (_currentIndex >= widget.points.length - 1) {
      _currentIndex = 0;
    }

    setState(() => _isPlaying = true);
    _startTimer();
  }

  void _startTimer() {
    _playbackTimer?.cancel();
    final stepSize = math.max(1, (_speedMultiplier / 10).round());
    final intervalMs = _speedMultiplier <= 5 ? 120 : 60;

    _playbackTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (!mounted) return;
      if (_currentIndex + stepSize >= widget.points.length - 1) {
        _playbackTimer?.cancel();
        setState(() {
          _currentIndex = widget.points.length - 1;
          _isPlaying = false;
        });
      } else {
        setState(() => _currentIndex += stepSize);
      }
    });
  }

  void _cycleSpeed() {
    const speeds = [1, 5, 10, 20, 60];
    final nextIdx = (speeds.indexOf(_speedMultiplier) + 1) % speeds.length;
    setState(() => _speedMultiplier = speeds[nextIdx]);
    if (_isPlaying) _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: Text('No GPS coordinates found in track.')),
      );
    }

    final current = widget.points[_currentIndex];
    final timeStr = current.timestampUtc != null
        ? '${DateFormat('HH:mm:ss').format(current.timestampUtc!)}Z'
        : 'Pt ${_currentIndex + 1}/${widget.points.length}';
    final altStr =
        current.altMslFt != null ? '${current.altMslFt!.round()} ft' : '--';
    final gsStr = current.groundSpeedKt != null
        ? '${current.groundSpeedKt!.round()} kt'
        : '--';
    final crsStr = current.courseDeg != null
        ? '${current.courseDeg!.round().toString().padLeft(3, '0')}°'
        : '--';

    return Scaffold(
      appBar: AppBar(
        title: Text('Track Replay • ${widget.title}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (widget.warningNote != null && widget.warningNote!.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Colors.amberAccent,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.warningNote!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          // --- SUMMARY METRICS BAR ---
          Row(
            children: [
              _summaryChip(
                'Dist',
                '${widget.distanceNm.toStringAsFixed(1)} NM',
                Colors.lightBlueAccent,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                'Max Alt',
                '${widget.maxAltitudeFt.round()} ft',
                Colors.purpleAccent,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                'Max GS',
                '${widget.maxSpeedKt.round()} kt',
                Colors.greenAccent,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                'Time',
                widget.durationMin > 0
                    ? FlightTime.formatHHMM(widget.durationMin)
                    : '--',
                Colors.orangeAccent,
              ),
            ],
          ),

          const SizedBox(height: 12),

          // --- 2D INTERACTIVE ROUTE PLOTTER ---
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 300,
              decoration: BoxDecoration(
                color: const Color(0xFF0C1320),
                border: Border.all(
                    color: Colors.blueAccent.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                children: [
                  InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 6.0,
                    child: SizedBox(
                      width: double.infinity,
                      height: 300,
                      child: CustomPaint(
                        painter: _FlightTrackPainter(
                          points: widget.points,
                          activeIndex: _currentIndex,
                          maxAltFt: widget.maxAltitudeFt,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${widget.sourceFormat} • Pinch to Zoom',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'N ▲',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.lightBlueAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // --- LIVE TELEMETRY HUD ---
          Card(
            color: Colors.white.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _hudMetric('UTC', timeStr),
                  _hudMetric('ALT MSL', altStr),
                  _hudMetric('GS', gsStr),
                  _hudMetric('TRK', crsStr),
                  if (current.pitchDeg != null)
                    _hudMetric(
                      'PITCH',
                      '${current.pitchDeg!.toStringAsFixed(1)}°',
                    ),
                ],
              ),
            ),
          ),

          // --- PLAYBACK SCRUBBER ---
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _isPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill,
                  color: Colors.blueAccent,
                  size: 36,
                ),
                onPressed: _togglePlayback,
              ),
              Expanded(
                child: Slider(
                  value: _currentIndex.toDouble(),
                  min: 0,
                  max: math.max(1, widget.points.length - 1).toDouble(),
                  onChanged: (v) {
                    setState(() => _currentIndex = v.round());
                  },
                ),
              ),
              TextButton(
                onPressed: _cycleSpeed,
                child: Text(
                  '${_speedMultiplier}x',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.orangeAccent,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // --- ALTITUDE PROFILE CHART (FL_CHART) ---
          const Text(
            'Altitude Profile (ft MSL)',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.blueAccent,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 170,
            padding: const EdgeInsets.fromLTRB(8, 12, 14, 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: _buildAltitudeChart(),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildAltitudeChart() {
    final List<FlSpot> spots = [];
    for (int i = 0; i < widget.points.length; i++) {
      final alt = widget.points[i].altMslFt;
      if (alt != null) {
        spots.add(FlSpot(i.toDouble(), alt));
      }
    }

    if (spots.length < 2) {
      return const Center(
        child: Text(
          'No altitude telemetry present in track.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      );
    }

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (val, meta) => Text(
                val.toInt().toString(),
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ),
          ),
        ),
        extraLinesData: ExtraLinesData(
          verticalLines: [
            VerticalLine(
              x: _currentIndex.toDouble(),
              color: Colors.amberAccent,
              strokeWidth: 2,
            ),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: Colors.cyanAccent,
            barWidth: 2.2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: Colors.cyanAccent.withValues(alpha: 0.16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hudMetric(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Colors.grey),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _FlightTrackPainter extends CustomPainter {
  final List<TrackPoint> points;
  final int activeIndex;
  final double maxAltFt;

  const _FlightTrackPainter({
    required this.points,
    required this.activeIndex,
    required this.maxAltFt,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    // 1. Subtle aviation plotter grid
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    const gridSteps = 6;
    for (int i = 1; i < gridSteps; i++) {
      final dx = size.width * (i / gridSteps);
      final dy = size.height * (i / gridSteps);
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), gridPaint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), gridPaint);
    }

    // 2. Compute cosine-corrected equirectangular bounding box
    double minLat = points.first.lat;
    double maxLat = points.first.lat;
    double minLon = points.first.lon;
    double maxLon = points.first.lon;

    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }

    final midLatRad = ((minLat + maxLat) / 2.0) * math.pi / 180.0;
    final cosLat = math.max(0.15, math.cos(midLatRad));

    final spanX = math.max(0.004, (maxLon - minLon) * cosLat);
    final spanY = math.max(0.004, maxLat - minLat);

    const pad = 34.0;
    final drawW = size.width - (pad * 2);
    final drawH = size.height - (pad * 2);
    final scale = math.min(drawW / spanX, drawH / spanY);

    final offsetX = pad + (drawW - (spanX * scale)) / 2.0;
    final offsetY = pad + (drawH - (spanY * scale)) / 2.0;

    Offset project(TrackPoint p) {
      final x = offsetX + ((p.lon - minLon) * cosLat * scale);
      final y = offsetY + ((maxLat - p.lat) * scale);
      return Offset(x, y);
    }

    // 3. Draw direct great-circle reference line (faint dashed look)
    final startPt = project(points.first);
    final endPt = project(points.last);
    final directPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.2;
    canvas.drawLine(startPt, endPt, directPaint);

    // 4. Draw altitude-colored track segments
    final safeMaxAlt = math.max(1000.0, maxAltFt);
    for (int i = 1; i < points.length; i++) {
      final p1 = project(points[i - 1]);
      final p2 = project(points[i]);
      final altRatio =
          ((points[i].altMslFt ?? 0.0) / safeMaxAlt).clamp(0.0, 1.0);
      final segColor = Color.lerp(
        Colors.greenAccent,
        Colors.purpleAccent,
        altRatio,
      )!;
      final isPassed = i <= activeIndex;

      final segPaint = Paint()
        ..color = isPassed ? segColor : segColor.withValues(alpha: 0.28)
        ..strokeWidth = isPassed ? 3.0 : 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p1, p2, segPaint);
    }

    // 5. Departure (green) & Arrival (orange) markers
    canvas.drawCircle(startPt, 6, Paint()..color = Colors.greenAccent);
    canvas.drawCircle(endPt, 6, Paint()..color = Colors.orangeAccent);

    // 6. Active aircraft position chevron rotated to track course
    final activePoint = points[activeIndex];
    final activeOffset = project(activePoint);
    final headingRad = ((activePoint.courseDeg ?? 0.0) * math.pi / 180.0);

    canvas.save();
    canvas.translate(activeOffset.dx, activeOffset.dy);
    canvas.rotate(headingRad);

    final chevron = Path()
      ..moveTo(0, -10)
      ..lineTo(7, 8)
      ..lineTo(0, 4)
      ..lineTo(-7, 8)
      ..close();
    canvas.drawPath(chevron, Paint()..color = Colors.amberAccent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FlightTrackPainter oldDelegate) {
    return oldDelegate.activeIndex != activeIndex ||
        oldDelegate.points != points;
  }
}
