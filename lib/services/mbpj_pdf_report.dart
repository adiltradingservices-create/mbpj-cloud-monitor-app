import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class MbpjPdfReportService {
  static Future<void> exportAndPreviewRange(Map<String, dynamic> rangeData) async {
    final pdf = pw.Document();
    final site = rangeData['site'] as Map<String, dynamic>? ?? {};
    final summary = rangeData['summary'] as Map<String, dynamic>? ?? {};
    final daily = rangeData['daily_summary'] as List<dynamic>? ?? [];
    final devices = (rangeData['devices'] as List<dynamic>? ?? []).where((d) {
      final scope = (rangeData['report_scope'] ?? 'all').toString();
      if (scope == 'sound') return d['device_type'] == 'sound_meter';
      if (scope == 'vibration') return d['device_type'] == 'vibration_meter';
      return d['device_type'] == 'sound_meter' || d['device_type'] == 'vibration_meter';
    }).toList();

    final siteName = (site['site_name'] ?? 'Construction Site').toString();
    final clientName = (site['client_name'] ?? 'AvaLand Central Geo').toString();
    final permitNo = (site['permit_no'] ?? 'MBPJ/ENG/2026/').toString();
    final startDate = (rangeData['start_date'] ?? '').toString();
    final endDate = (rangeData['end_date'] ?? '').toString();
    final scope = (rangeData['report_scope'] ?? 'all').toString();
    final dayLimit = double.tryParse(site['db_day_limit']?.toString() ?? '75') ?? 75.0;
    final nightLimit = double.tryParse(site['db_night_limit']?.toString() ?? '65') ?? 65.0;
    final vibLimit = double.tryParse(site['vib_limit_mms']?.toString() ?? '5') ?? 5.0;

    final headers = scope == 'sound'
        ? ['Date', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Sound Exceedances', 'Samples']
        : scope == 'vibration'
            ? ['Date', 'Vib Limit (mm/s)', 'Peak Vib (mm/s PPV)', 'Vib Exceedances', 'Samples']
            : ['Date', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Peak Vib (mm/s)', 'Exceedances', 'Samples'];

    final rows = daily.map((d) {
      if (scope == 'sound') {
        return ['${d['date']}', '${d['laeq']}', '${d['l10']}', '${d['l90']}', '${d['lmax']}', '${d['exceedances']}', '${d['samples']}'];
      } else if (scope == 'vibration') {
        return ['${d['date']}', '${vibLimit.toStringAsFixed(1)}', '${d['peak_vib']}', '${d['exceedances']}', '${d['samples']}'];
      }
      return ['${d['date']}', '${d['laeq']}', '${d['l10']}', '${d['l90']}', '${d['lmax']}', '${d['peak_vib']}', '${d['exceedances']}', '${d['samples']}'];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '$siteName - Multi-Day MBPJ / DOE Compliance Summary ($startDate to $endDate)',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900),
              ),
              pw.Text('Client: $clientName  |  Permit: $permitNo', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellAlignment: pw.Alignment.center,
            cellPadding: const pw.EdgeInsets.all(4),
            headers: ['Period Days', 'Day/Night Limit', 'Overall LAeq', 'Overall L10', 'Overall L90', 'Overall Lmax', 'Peak Vib (mm/s)', 'Total Exceedances'],
            data: [[
              '${summary['days_count'] ?? 0} days',
              '${dayLimit.toStringAsFixed(0)} / ${nightLimit.toStringAsFixed(0)} dBA',
              '${summary['sound_laeq'] ?? 0} dBA',
              '${summary['sound_l10'] ?? 0} dBA',
              '${summary['sound_l90'] ?? 0} dBA',
              '${summary['sound_lmax'] ?? 0} dBA',
              '${summary['vib_peak_mms'] ?? 0} mm/s',
              '${summary['exceedance_count'] ?? 0}',
            ]],
          ),
          pw.SizedBox(height: 12),
          pw.Text('Daily Compliance Roll-Up Breakdown', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          if (rows.isEmpty)
            pw.Text('No telemetry records found between $startDate and $endDate.', style: const pw.TextStyle(fontSize: 9))
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.all(4),
              headers: headers,
              data: rows,
            ),
          if (devices.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Instrumentation Calibration & Traceability Verification (DOE / MBPJ Audit)',
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey400),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.teal900),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.all(3.5),
              headers: ['Sensor / Channel', 'TCP Port', 'Serial Number (S/N)', 'Calibration Cert No.', 'Valid Until'],
              data: devices.map((d) {
                final expRaw = (d['calibration_expiry'] ?? '').toString();
                final expStr = expRaw.length >= 10 ? expRaw.substring(0, 10) : 'Not Recorded';
                return [
                  '${d['device_label'] ?? d['device_type']}',
                  '${d['moxa_tcp_port'] ?? '-'}',
                  '${(d['serial_number'] ?? '').toString().isNotEmpty ? d['serial_number'] : 'Not Recorded'}',
                  '${(d['calibration_cert_no'] ?? '').toString().isNotEmpty ? d['calibration_cert_no'] : 'Not Recorded'}',
                  expStr,
                ];
              }).toList(),
            ),
          ],
        ],
      ),
    );

    final safeName = (site['site_name'] ?? 'Site').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final bytes = await pdf.save();
    await Printing.layoutPdf(
      name: '${safeName}_MultiDay_Compliance_${startDate}_to_$endDate.pdf',
      format: PdfPageFormat.a4.landscape,
      dynamicLayout: false,
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  static Future<void> exportAndPreview(Map<String, dynamic> reportData) async {
    final pdfBytes = await _buildPdf(reportData);
    final site = reportData['site'] ?? {};
    final safeName = (site['site_name'] ?? 'Site').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dateStr = (reportData['report_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();
    final scope = (reportData['report_scope'] ?? 'all').toString().toLowerCase();

    final fileTag = scope == 'sound'
        ? 'Sound_Level_Report'
        : scope == 'vibration'
            ? 'Vibration_Report'
            : 'Compliance_Report';

    await Printing.layoutPdf(
      name: '${safeName}_${fileTag}_$dateStr.pdf',
      format: PdfPageFormat.a4.landscape,
      dynamicLayout: false,
      onLayout: (PdfPageFormat format) async => pdfBytes,
    );
  }

  static Future<Uint8List> _buildPdf(Map<String, dynamic> data) async {
    final pdf = pw.Document();
    final scope = (data['report_scope'] ?? 'all').toString().toLowerCase();
    final bool includeSound = scope != 'vibration';
    final bool includeVib = scope != 'sound';

    final site = data['site'] as Map<String, dynamic>? ?? {};
    final allDevices = data['devices'] as List<dynamic>? ?? [];
    final devices = allDevices.where((d) {
      final t = d['device_type'];
      if (scope == 'sound') return t == 'sound_meter';
      if (scope == 'vibration') return t == 'vibration_meter';
      return t == 'sound_meter' || t == 'vibration_meter';
    }).toList();

    final summary = data['summary'] as Map<String, dynamic>? ?? {};
    final soundSeries = data['sound_series'] as List<dynamic>? ?? [];
    final vibSeries = data['vib_series'] as List<dynamic>? ?? [];
    final intervals = data['intervals'] as List<dynamic>? ?? [];

    final siteName = (site['site_name'] ?? 'Construction Site').toString();
    final clientName = (site['client_name'] ?? 'AvaLand Central Geo').toString();
    final permitNo = (site['permit_no'] ?? 'MBPJ/ENG/2026/').toString();
    final dayLimit = double.tryParse(site['db_day_limit']?.toString() ?? '75') ?? 75.0;
    final nightLimit = double.tryParse(site['db_night_limit']?.toString() ?? '65') ?? 65.0;
    final vibLimit = double.tryParse(site['vib_limit_mms']?.toString() ?? '5') ?? 5.0;

    final rawDate = (data['report_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();
    final parts = rawDate.split('-');
    final formattedDate = parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : rawDate;

    final soundSpots = <pw.PointChartValue>[];
    for (final pt in soundSeries) {
      final m = double.tryParse(pt['m']?.toString() ?? '0') ?? 0.0;
      final val = double.tryParse(pt['v']?.toString() ?? '0') ?? 0.0;
      if (m > 0 && val > 0) {
        soundSpots.add(pw.PointChartValue(m, val.clamp(35.0, 95.0)));
      }
    }
    soundSpots.sort((a, b) => a.x.compareTo(b.x));

    final vibSpots = <pw.PointChartValue>[];
    for (final pt in vibSeries) {
      final m = double.tryParse(pt['m']?.toString() ?? '0') ?? 0.0;
      final val = double.tryParse(pt['v']?.toString() ?? '0') ?? 0.0;
      if (m > 0 && val >= 0) {
        vibSpots.add(pw.PointChartValue(m, val.clamp(0.0, 20.0)));
      }
    }
    vibSpots.sort((a, b) => a.x.compareTo(b.x));

    final xTicks = List<double>.generate(48, (i) => i * 30.0);

    pw.Widget buildXAxisLabel(num v) {
      final m = v.round();
      String label;
      if (m == 0) {
        label = 'Time';
      } else {
        final h = m ~/ 60;
        final min = (m % 60).toString().padLeft(2, '0');
        label = '$h:$min:00';
      }
      return pw.Transform.rotateBox(
        angle: 1.5708,
        child: pw.Padding(
          padding: const pw.EdgeInsets.only(right: 4),
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
        ),
      );
    }

    // PAGE 1: Primary Full-Width Trend Chart (Sound chart for Sound/All, Vibration chart for Vibration-only)
    if (includeSound) {
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(20),
          build: (ctx) => pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 20),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(14),
              border: pw.Border.all(color: PdfColors.grey500, width: 0.9),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Center(
                  child: pw.Text(
                    '$siteName - Sound Level Report @ $formattedDate',
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.normal, color: PdfColors.black),
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Expanded(
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Chart(
                          grid: pw.CartesianGrid(
                            xAxis: pw.FixedAxis(
                              xTicks,
                              divisions: false,
                              color: PdfColors.grey500,
                              marginStart: 0,
                              marginEnd: 6,
                              buildLabel: buildXAxisLabel,
                            ),
                            yAxis: pw.FixedAxis(
                              const [35, 45, 55, 65, 75, 85, 95],
                              divisions: true,
                              divisionsColor: PdfColors.grey400,
                              color: PdfColors.grey500,
                              format: (v) => v.toStringAsFixed(2),
                              textStyle: const pw.TextStyle(fontSize: 8.5, color: PdfColors.black),
                            ),
                          ),
                          datasets: [
                            if (soundSpots.length >= 2)
                              pw.LineDataSet(
                                legend: 'Avg 60s (dBA)',
                                drawPoints: false,
                                color: PdfColors.black,
                                lineWidth: 1.3,
                                data: soundSpots,
                              ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 10),
                      pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Container(width: 16, height: 1.8, color: PdfColors.black),
                          pw.SizedBox(width: 5),
                          pw.Text('Avg 60s (dBA)', style: const pw.TextStyle(fontSize: 9, color: PdfColors.black)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      // Vibration-Only Page 1: Full-Width Landscape Vibration Graph
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(20),
          build: (ctx) => pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 20),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(14),
              border: pw.Border.all(color: PdfColors.grey500, width: 0.9),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Center(
                  child: pw.Text(
                    '$siteName - Vibration Level Report (mm/s PPV) @ $formattedDate',
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.normal, color: PdfColors.black),
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Expanded(
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Chart(
                          grid: pw.CartesianGrid(
                            xAxis: pw.FixedAxis(
                              xTicks,
                              divisions: false,
                              color: PdfColors.grey500,
                              marginStart: 0,
                              marginEnd: 6,
                              buildLabel: buildXAxisLabel,
                            ),
                            yAxis: pw.FixedAxis(
                              const [0, 2.5, 5, 10, 15, 20],
                              divisions: true,
                              divisionsColor: PdfColors.grey400,
                              color: PdfColors.grey500,
                              format: (v) => v.toStringAsFixed(2),
                              textStyle: const pw.TextStyle(fontSize: 8.5, color: PdfColors.black),
                            ),
                          ),
                          datasets: [
                            if (vibSpots.length >= 2)
                              pw.LineDataSet(
                                legend: 'Peak PPV (mm/s)',
                                drawPoints: false,
                                color: PdfColors.black,
                                lineWidth: 1.3,
                                data: vibSpots,
                              ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 10),
                      pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Container(width: 16, height: 1.8, color: PdfColors.black),
                          pw.SizedBox(width: 5),
                          pw.Text('Peak PPV (mm/s)', style: const pw.TextStyle(fontSize: 9, color: PdfColors.black)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Build scope-specific summary headers and row values
    final List<String> summaryHeaders;
    final List<String> summaryRow;
    final String summaryTitle;

    if (scope == 'sound') {
      summaryTitle = '$siteName - MBPJ / DOE Sound Level Compliance Summary ($formattedDate)';
      summaryHeaders = ['Day/Night Limit', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Alerts'];
      summaryRow = [
        '${dayLimit.toStringAsFixed(0)} / ${nightLimit.toStringAsFixed(0)} dBA',
        '${summary['sound_laeq'] ?? 0.0}',
        '${summary['sound_l10'] ?? 0.0}',
        '${summary['sound_l90'] ?? 0.0}',
        '${summary['sound_lmax'] ?? 0.0}',
        '${summary['exceedance_count'] ?? 0}',
      ];
    } else if (scope == 'vibration') {
      summaryTitle = '$siteName - MBPJ / DOE Vibration Compliance Summary ($formattedDate)';
      summaryHeaders = ['Vibration Limit', 'Peak Vibration (mm/s PPV)', 'Vibration Alerts'];
      summaryRow = [
        '${vibLimit.toStringAsFixed(1)} mm/s',
        '${summary['vib_peak_mms'] ?? 0.0}',
        '${summary['exceedance_count'] ?? 0}',
      ];
    } else {
      summaryTitle = '$siteName - MBPJ / DOE Compliance Summary & Vibration Log ($formattedDate)';
      summaryHeaders = ['Day/Night Limit', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Peak Vib (mm/s)', 'Vib Limit', 'Alerts'];
      summaryRow = [
        '${dayLimit.toStringAsFixed(0)} / ${nightLimit.toStringAsFixed(0)} dBA',
        '${summary['sound_laeq'] ?? 0.0}',
        '${summary['sound_l10'] ?? 0.0}',
        '${summary['sound_l90'] ?? 0.0}',
        '${summary['sound_lmax'] ?? 0.0}',
        '${summary['vib_peak_mms'] ?? 0.0}',
        '${vibLimit.toStringAsFixed(1)} mm/s',
        '${summary['exceedance_count'] ?? 0}',
      ];
    }

    // Build scope-specific 15-minute interval headers and rows
    final List<String> intervalHeaders;
    final List<List<String>> intervalRows;

    if (scope == 'sound') {
      intervalHeaders = ['Interval Start', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Exceedances'];
      intervalRows = intervals.reversed.take(48).map((row) {
        final ts = row['interval_start'].toString().replaceFirst('T', ' ').substring(0, 16);
        return [ts, '${row['laeq']}', '${row['l10']}', '${row['l90']}', '${row['lmax']}', '${row['exceedances']}'];
      }).toList();
    } else if (scope == 'vibration') {
      intervalHeaders = ['Interval Start', 'Peak Vibration (mm/s PPV)', 'Exceedances'];
      intervalRows = intervals.reversed.take(48).map((row) {
        final ts = row['interval_start'].toString().replaceFirst('T', ' ').substring(0, 16);
        return [ts, '${row['peak_vib']}', '${row['exceedances']}'];
      }).toList();
    } else {
      intervalHeaders = ['Interval Start', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Peak Vib (mm/s)', 'Exceedances'];
      intervalRows = intervals.reversed.take(48).map((row) {
        final ts = row['interval_start'].toString().replaceFirst('T', ' ').substring(0, 16);
        return [ts, '${row['laeq']}', '${row['l10']}', '${row['l90']}', '${row['lmax']}', '${row['peak_vib']}', '${row['exceedances']}'];
      }).toList();
    }

    // PAGE 2+: Compliance Summary, Optional Secondary Chart, 15-Minute Table & Calibration Footer
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                summaryTitle,
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900),
              ),
              pw.Text(
                'Client: $clientName  |  Permit: $permitNo',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellAlignment: pw.Alignment.center,
            cellPadding: const pw.EdgeInsets.all(4),
            headers: summaryHeaders,
            data: [summaryRow],
          ),
          if (scope == 'all' && vibSpots.length >= 2) ...[
            pw.SizedBox(height: 10),
            pw.Text('$siteName - Vibration Level Report (mm/s PPV - 60s Avg) @ $formattedDate',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 135,
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                borderRadius: pw.BorderRadius.circular(10),
                border: pw.Border.all(color: PdfColors.grey500, width: 0.8),
              ),
              child: pw.Chart(
                grid: pw.CartesianGrid(
                  xAxis: pw.FixedAxis(xTicks, format: (v) => v % 120 == 0 ? '${v.round() ~/ 60}:00' : ''),
                  yAxis: pw.FixedAxis(const [0, 5, 10, 15, 20], divisions: true, format: (v) => v.toStringAsFixed(1)),
                ),
                datasets: [
                  pw.LineDataSet(drawPoints: false, color: PdfColors.black, lineWidth: 1.1, data: vibSpots),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 10),
          pw.Text('15-Minute Statistical Interval Table (DOE / MBPJ Submission)',
              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          if (intervalRows.isEmpty)
            pw.Text('No 15-minute intervals recorded for $formattedDate.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700))
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.all(3.5),
              headers: intervalHeaders,
              data: intervalRows,
            ),
          if (devices.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Instrumentation Calibration & Traceability Verification (DOE / MBPJ Audit)',
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey400),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.teal900),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.all(3.5),
              headers: ['Sensor / Channel', 'TCP Port', 'Serial Number (S/N)', 'Calibration Cert No.', 'Valid Until'],
              data: devices.map((d) {
                final expRaw = (d['calibration_expiry'] ?? '').toString();
                final expStr = expRaw.length >= 10 ? expRaw.substring(0, 10) : 'Not Recorded';
                return [
                  '${d['device_label'] ?? d['device_type']}',
                  '${d['moxa_tcp_port'] ?? '-'}',
                  '${(d['serial_number'] ?? '').toString().isNotEmpty ? d['serial_number'] : 'Not Recorded'}',
                  '${(d['calibration_cert_no'] ?? '').toString().isNotEmpty ? d['calibration_cert_no'] : 'Not Recorded'}',
                  expStr,
                ];
              }).toList(),
            ),
          ],
        ],
      ),
    );

    return pdf.save();
  }
}