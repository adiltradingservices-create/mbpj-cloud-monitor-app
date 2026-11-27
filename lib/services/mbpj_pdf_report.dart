import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class MbpjPdfReportService {
  static Future<void> exportAndPreview(Map<String, dynamic> reportData) async {
    final pdfBytes = await _buildPdf(reportData);
    final site = reportData['site'] ?? {};
    final safeName = (site['site_name'] ?? 'Site').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dateStr = (reportData['report_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();

    await Printing.layoutPdf(
      name: '${safeName}_Sound_Level_Report_$dateStr.pdf',
      format: PdfPageFormat.a4.landscape,
      dynamicLayout: false,
      onLayout: (PdfPageFormat format) async => pdfBytes,
    );
  }

  static Future<Uint8List> _buildPdf(Map<String, dynamic> data) async {
    final pdf = pw.Document();
    final site = data['site'] as Map<String, dynamic>? ?? {};
    final summary = data['summary'] as Map<String, dynamic>? ?? {};
    final soundSeries = data['sound_series'] as List<dynamic>? ?? [];
    final vibSeries = data['vib_series'] as List<dynamic>? ?? [];
    final intervals = data['intervals'] as List<dynamic>? ?? [];

    final siteName = (site['site_name'] ?? 'Construction Site').toString();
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

    final xTicks = List<double>.generate(48, (i) => i * 30.0);

    // PAGE 1: Full-Width Landscape Rounded Card Sound Level Graph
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
                            buildLabel: (v) {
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
                                  padding: const pw.EdgeInsets.only(right: 5),
                                  child: pw.Text(label, style: const pw.TextStyle(fontSize: 7, color: PdfColors.black)),
                                ),
                              );
                            },
                          ),
                          yAxis: pw.FixedAxis(
                            [35, 45, 55, 65, 75, 85, 95],
                            divisions: true,
                            divisionsColor: PdfColors.grey400,
                            color: PdfColors.grey500,
                            format: (v) => v.toStringAsFixed(2),
                            textStyle: const pw.TextStyle(fontSize: 8, color: PdfColors.black),
                          ),
                        ),
                        datasets: [
                          pw.LineDataSet(
                            drawPoints: false,
                            isCurved: false,
                            color: PdfColors.black,
                            lineWidth: 1.2,
                            data: soundSpots.isNotEmpty
                                ? soundSpots
                                : [const pw.PointChartValue(0, 35), const pw.PointChartValue(1410, 35)],
                          ),
                        ],
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 8, top: 40),
                      child: pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Container(width: 14, height: 1.5, color: PdfColors.black),
                          pw.SizedBox(width: 4),
                          pw.Text('Avg 60s', style: const pw.TextStyle(fontSize: 8, color: PdfColors.black)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // PAGE 2: Compliance Summary, Vibration Trend & 15-Minute DOE/MBPJ Table
    final vibSpots = <pw.PointChartValue>[];
    for (final pt in vibSeries) {
      final m = double.tryParse(pt['m']?.toString() ?? '0') ?? 0.0;
      final val = double.tryParse(pt['v']?.toString() ?? '0') ?? 0.0;
      if (m > 0) vibSpots.add(pw.PointChartValue(m, val.clamp(0.0, 20.0)));
    }
    vibSpots.sort((a, b) => a.x.compareTo(b.x));

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('$siteName - MBPJ / DOE Compliance Summary & Vibration Log ($formattedDate)',
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.Text('Client: ${site['client_name'] ?? '-'}  |  Permit: ${site['mbpj_permit_no'] ?? '-'}',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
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
            headers: ['Day/Night Limit', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Peak Vib (mm/s)', 'Vib Limit', 'Alerts'],
            data: [
              [
                '${dayLimit.toStringAsFixed(0)} / ${nightLimit.toStringAsFixed(0)} dBA',
                '${summary['sound_laeq'] ?? 0.0}',
                '${summary['sound_l10'] ?? 0.0}',
                '${summary['sound_l90'] ?? 0.0}',
                '${summary['sound_lmax'] ?? 0.0}',
                '${summary['vib_peak_mms'] ?? 0.0}',
                '${vibLimit.toStringAsFixed(1)} mm/s',
                '${summary['exceedance_count'] ?? 0}',
              ],
            ],
          ),
          if (vibSpots.length >= 2) ...[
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
                  yAxis: pw.FixedAxis([0, 5, 10, 15, 20], divisions: true, format: (v) => v.toStringAsFixed(1)),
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
          if (intervals.isEmpty)
            pw.Text('No 15-minute intervals recorded for $formattedDate.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700))
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.all(3.5),
              headers: ['Interval Start', 'LAeq (dBA)', 'L10 (dBA)', 'L90 (dBA)', 'Lmax (dBA)', 'Peak Vib (mm/s)', 'Exceedances'],
              data: intervals.reversed.take(48).map((row) {
                final ts = row['interval_start'].toString().replaceFirst('T', ' ').substring(0, 16);
                return [ts, '${row['laeq']}', '${row['l10']}', '${row['l90']}', '${row['lmax']}', '${row['peak_vib']}', '${row['exceedances']}'];
              }).toList(),
            ),
        ],
      ),
    );

    return pdf.save();
  }
}
