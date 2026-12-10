import 'package:share_plus/share_plus.dart';
import '../core/responsive.dart';
import '../features/admin/site_customizer_dialog.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../core/api_config.dart';
import '../services/api_service.dart';
import '../services/mbpj_pdf_report.dart';
import '../services/telemetry_socket.dart';
import '../widgets/db_gauge_widget.dart';

class SiteDetailScreen extends StatefulWidget {
  final Map<String, dynamic> site;

  const SiteDetailScreen({super.key, required this.site});

  @override
  State<SiteDetailScreen> createState() => _SiteDetailScreenState();
}

class _SiteDetailScreenState extends State<SiteDetailScreen> {
  final TelemetrySocketService _socketService = TelemetrySocketService();
  StreamSubscription? _sub;

  late Map<String, dynamic> _site;
  bool _isAdmin = false;
  bool _exportingPdf = false;
  bool _exportingExcel = false;
  bool _sharingMagicLink = false;
  DateTime _selectedReportDate = DateTime.now();

  final Map<int, double> _liveValues = {};
  final Map<int, double> _peakValues = {};
  final Map<int, bool> _onlineStatus = {};
  final List<FlSpot> _soundSpots = [];
  final List<FlSpot> _vibSpots = [];
  final List<dynamic> _liveEvents = [];
  dynamic _activeBreach;
  int _sessionBreachCount = 0;

  List<dynamic> _cloudClips = [];
  String? _activeVideoUrl;
  String _activeVideoTitle = 'Live CCTV Feed';

  @override
  void initState() {
    super.initState();
    _site = Map<String, dynamic>.from(widget.site);
    _checkRole();
    _initDevices();

    _socketService.connect();
    _sub = _socketService.stream.listen((event) {
      if (event['siteId'] == _site['id'] && mounted) {
        setState(() {
          final devId = event['deviceId'] as int;
          final val = (event['value'] as num).toDouble();
          final type = (event['deviceType'] ?? '').toString();
          final label = (event['deviceLabel'] ?? 'Sensor').toString();
          final unit = (event['unit'] ?? '').toString();
          final exceeded = event['exceeded'] == true;

          _liveValues[devId] = val;
          _onlineStatus[devId] = true;
          if (val > (_peakValues[devId] ?? 0.0)) {
            _peakValues[devId] = val;
          }

          if (type == 'sound_meter') {
            final nextX = _soundSpots.isEmpty ? 0.0 : _soundSpots.last.x + 1;
            _soundSpots.add(FlSpot(nextX, val));
            if (_soundSpots.length > 50) _soundSpots.removeAt(0);
          } else if (type == 'vibration_meter') {
            final nextX = _vibSpots.isEmpty ? 0.0 : _vibSpots.last.x + 1;
            _vibSpots.add(FlSpot(nextX, val));
            if (_vibSpots.length > 50) _vibSpots.removeAt(0);
          }

          final nowMyt = DateTime.now().toUtc().add(const Duration(hours: 8));
          final timeStr =
              '${nowMyt.hour.toString().padLeft(2, '0')}:${nowMyt.minute.toString().padLeft(2, '0')}:${nowMyt.second.toString().padLeft(2, '0')}';

          if (exceeded) {
            _sessionBreachCount += 1;
            _activeBreach = {
              'label': label,
              'value': val,
              'unit': unit,
              'time': timeStr,
              'type': type,
            };
            SystemSound.play(SystemSoundType.alert);
          }

          _liveEvents.insert(0, {
            'label': label,
            'value': val,
            'unit': unit,
            'time': timeStr,
            'exceeded': exceeded,
            'type': type,
          });
          if (_liveEvents.length > 25) _liveEvents.removeLast();
        });
      }
    });
  }

  Future<void> _checkRole() async {
    final user = await ApiService.getSavedUser();
    if (mounted && user != null) {
      setState(() => _isAdmin = user['role'] == 'admin');
    }
  }

  void _initDevices() {
    final devices = (_site['devices'] as List<dynamic>? ?? []);
    for (var d in devices) {
      _onlineStatus[d['id']] = (d['is_online'] == 1 || d['is_online'] == true);
      if (d['device_type'] == 'cctv_camera' && _activeVideoUrl == null) {
        final path = d['stream_path'];
        if (path != null && path.toString().isNotEmpty) {
          _activeVideoUrl = '${ApiConfig.hlsBaseUrl}/$path/index.m3u8';
          _activeVideoTitle = '${d['device_label']} - LIVE';
          _loadCloudClips(path);
        }
      }
      if (d['device_type'] == 'sound_meter') {
        _loadHistory(d['id'], isSound: true);
      } else if (d['device_type'] == 'vibration_meter') {
        _loadHistory(d['id'], isSound: false);
      }
    }
  }

  Future<void> _reloadSite() async {
    try {
      final sites = await ApiService.getSites();
      final updated = sites.firstWhere((s) => s['id'] == _site['id'], orElse: () => _site);
      if (mounted) {
        setState(() {
          _site = Map<String, dynamic>.from(updated);
          _initDevices();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadHistory(int deviceId, {required bool isSound}) async {
    final logs = await ApiService.getTelemetryHistory(deviceId);
    if (!mounted) return;
    setState(() {
      final targetList = isSound ? _soundSpots : _vibSpots;
      targetList.clear();
      _peakValues[deviceId] = 0.0;
      for (int i = 0; i < logs.length; i++) {
        final v = double.parse(logs[i]['metric_value'].toString());
        targetList.add(FlSpot(i.toDouble(), v));
        if (v > (_peakValues[deviceId] ?? 0.0)) _peakValues[deviceId] = v;
      }
    });
  }

  Future<void> _loadCloudClips(String streamPath) async {
    final clips = await ApiService.getRecordings(streamPath);
    if (mounted) setState(() => _cloudClips = clips);
  }

  String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _displayDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  Future<void> _openCalibrationDialog() async {
    final meters = (_site['devices'] as List<dynamic>? ?? [])
        .where((d) => d['device_type'] == 'sound_meter' || d['device_type'] == 'vibration_meter')
        .map((d) => Map<String, dynamic>.from(d))
        .toList();

    if (meters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No sound or vibration meters configured for this site.')),
      );
      return;
    }

    int selectedIdx = 0;
    final snCtrl = TextEditingController(text: (meters[0]['serial_number'] ?? '').toString());
    final certCtrl = TextEditingController(text: (meters[0]['calibration_cert_no'] ?? '').toString());
    String expDate = (meters[0]['calibration_expiry'] ?? '').toString();
    if (expDate.length >= 10) expDate = expDate.substring(0, 10);
    bool saving = false;

    void loadMeter(int idx) {
      selectedIdx = idx;
      snCtrl.text = (meters[idx]['serial_number'] ?? '').toString();
      certCtrl.text = (meters[idx]['calibration_cert_no'] ?? '').toString();
      final raw = (meters[idx]['calibration_expiry'] ?? '').toString();
      expDate = raw.length >= 10 ? raw.substring(0, 10) : '';
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF111827),
          title: const Row(
            children: [
              Icon(Icons.verified_outlined, color: Color(0xFF2DD4BF)),
              SizedBox(width: 8),
              Text('Sensor Calibration & Audit Info', style: TextStyle(color: Colors.white, fontSize: 17)),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedIdx,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Select Meter',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(meters.length, (i) {
                    final m = meters[i];
                    return DropdownMenuItem(
                      value: i,
                      child: Text('${m['device_label']} (Port ${m['moxa_tcp_port']})'),
                    );
                  }),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => loadMeter(v));
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: snCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Meter Serial Number (S/N)',
                    hintText: 'e.g. SL-801-2026-0492',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: certCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'SAMM / ISO Calibration Certificate No.',
                    hintText: 'e.g. SAMM-CAL-2026-8841',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_available, color: Color(0xFF2DD4BF)),
                  label: Text(
                    expDate.isEmpty ? 'Select Calibration Expiry Date' : 'Valid Until: $expDate',
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () async {
                    final initial = DateTime.tryParse(expDate) ?? DateTime.now().add(const Duration(days: 365));
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: initial,
                      firstDate: DateTime(2024, 1, 1),
                      lastDate: DateTime(2035, 12, 31),
                    );
                    if (picked != null) {
                      setDlgState(() => expDate = _isoDate(picked));
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save, size: 16),
              label: Text(saving ? 'Saving...' : 'Save & Log Audit'),
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() => saving = true);
                      try {
                        final devId = (meters[selectedIdx]['id'] as num).toInt();
                        await ApiService.updateDeviceCalibration(
                          devId,
                          serialNumber: snCtrl.text,
                          calibrationCertNo: certCtrl.text,
                          calibrationExpiry: expDate,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _reloadSite();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Calibration certificate updated & recorded in audit log.'),
                              backgroundColor: Color(0xFF0D9488),
                            ),
                          );
                        }
                      } catch (e) {
                        setDlgState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save error: $e'), backgroundColor: Colors.redAccent),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMultiDayReportDialog() async {
    DateTimeRange range = DateTimeRange(
      start: DateTime.now().subtract(const Duration(days: 6)),
      end: DateTime.now(),
    );
    String scope = 'all';
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF111827),
          title: const Row(
            children: [
              Icon(Icons.date_range, color: Color(0xFF38BDF8)),
              SizedBox(width: 8),
              Text('Multi-Day Compliance Roll-Up', style: TextStyle(color: Colors.white, fontSize: 17)),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month, color: Color(0xFF38BDF8)),
                  label: Text(
                    '${_isoDate(range.start)}  →  ${_isoDate(range.end)} (${range.duration.inDays + 1} days)',
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () async {
                    final picked = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                      lastDate: DateTime.now(),
                      initialDateRange: range,
                    );
                    if (picked != null) setDlg(() => range = picked);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: scope,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Sensor Scope',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Combined (Sound + Vibration)')),
                    DropdownMenuItem(value: 'sound', child: Text('Sound Level Meter Only (dBA)')),
                    DropdownMenuItem(value: 'vibration', child: Text('Vibration Meter Only (mm/s)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => scope = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
              icon: const Icon(Icons.picture_as_pdf, size: 16),
              label: const Text('PDF Roll-Up'),
              onPressed: busy ? null : () async {
                setDlg(() => busy = true);
                try {
                  final data = await ApiService.getSiteRangeReport(
                    _site['id'],
                    startDate: _isoDate(range.start),
                    endDate: _isoDate(range.end),
                    type: scope,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  await MbpjPdfReportService.exportAndPreviewRange(data);
                } catch (e) {
                  setDlg(() => busy = false);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Multi-day PDF error: $e'), backgroundColor: Colors.redAccent));
                  }
                }
              },
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF15803D), foregroundColor: Colors.white),
              icon: const Icon(Icons.table_view, size: 16),
              label: const Text('Excel Roll-Up'),
              onPressed: busy ? null : () async {
                setDlg(() => busy = true);
                try {
                  final sIso = _isoDate(range.start);
                  final eIso = _isoDate(range.end);
                  final bytes = await ApiService.downloadSiteRangeExcel(
                    _site['id'],
                    startDate: sIso,
                    endDate: eIso,
                    type: scope,
                  );
                  final dir = await getApplicationDocumentsDirectory();
                  final safeName = (_site['site_name'] ?? 'Site').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
                  final file = File('${dir.path}${Platform.pathSeparator}${safeName}_Range_${sIso}_to_$eIso.xlsx');
                  await file.writeAsBytes(bytes, flush: true);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await OpenFilex.open(file.path);
                } catch (e) {
                  setDlg(() => busy = false);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Multi-day Excel error: $e'), backgroundColor: Colors.redAccent));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickReportDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedReportDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF0D9488),
              onPrimary: Colors.white,
              surface: Color(0xFF161F30),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedReportDate = picked);
    }
  }

  
  Future<void> _handleShareMagicLink() async {
    if (_sharingMagicLink) return;
    setState(() => _sharingMagicLink = true);
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generating 7-day read-only client portal link...')),
      );
      final siteId = (_site['id'] as num).toInt();
      final siteName = (_site['site_name'] ?? 'MBPJ Site').toString();
      final url = await ApiService.createMagicLink(siteId);
      if (url.isEmpty) throw Exception('Server returned empty portal URL');

      await SharePlus.instance.share(
        ShareParams(
          text: '📊 *MBPJ Live Compliance Portal - $siteName*\n'
              'View live Sound (dBA) & Vibration (mm/s) gauges and download 24h CSV reports (valid for 7 days):\n'
              '$url',
          subject: 'MBPJ Compliance Portal - $siteName',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Magic link error: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _sharingMagicLink = false);
    }
  }
  Future<void> _handleExportPdf({String reportType = 'all'}) async {
    setState(() => _exportingPdf = true);
    try {
      final report = Map<String, dynamic>.from(
        await ApiService.getSiteReport(
          _site['id'],
          date: _isoDate(_selectedReportDate),
          type: reportType,
        ),
      );
      report['report_scope'] = reportType;
      if (reportType == 'sound') {
        report['vib_series'] = <dynamic>[];
      } else if (reportType == 'vibration') {
        report['sound_series'] = <dynamic>[];
      }
      await MbpjPdfReportService.exportAndPreview(report);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF Export error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _handleExportExcel({String reportType = 'all'}) async {
    setState(() => _exportingExcel = true);
    try {
      final iso = _isoDate(_selectedReportDate);
      final bytes = await ApiService.downloadSiteExcel(
        _site['id'],
        date: iso,
        type: reportType,
      );
      final dir = await getApplicationDocumentsDirectory();
      final safeName = (_site['site_name'] ?? 'Site').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final tag = reportType == 'sound'
          ? 'Sound_Report'
          : reportType == 'vibration'
            ? 'Vibration_Report'
            : 'Full_Compliance_Report';
      final file = File('${dir.path}${Platform.pathSeparator}${safeName}_${tag}_$iso.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await OpenFilex.open(file.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel Export error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingExcel = false);
    }
  }

  double _calcLiveLAeq() {
    if (_soundSpots.isEmpty) return 0.0;
    final sum = _soundSpots.fold<double>(0.0, (acc, s) => acc + math.pow(10, s.y / 10));
    return 10 * (math.log(sum / _soundSpots.length) / math.ln10);
  }

  double _calcPercentile(List<FlSpot> spots, int pct) {
    if (spots.isEmpty) return 0.0;
    final sorted = spots.map((e) => e.y).toList()..sort((a, b) => b.compareTo(a));
    final idx = ((pct / 100.0) * sorted.length).floor().clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  @override
  void dispose() {
    _sub?.cancel();
    _socketService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final devices = (_site['devices'] as List<dynamic>? ?? []);
    final meters = devices.where((d) => d['device_type'] != 'cctv_camera').toList();
    final soundMeters = devices.where((d) => d['device_type'] == 'sound_meter').toList();
    final vibMeters = devices.where((d) => d['device_type'] == 'vibration_meter').toList();
    final cameras = devices.where((d) => d['device_type'] == 'cctv_camera').toList();

    final double dbLimit = double.tryParse(_site['db_day_limit'].toString()) ?? 75.0;
    final double nightLimit = double.tryParse(_site['db_night_limit'].toString()) ?? 65.0;
    final double vibLimit = double.tryParse(_site['vib_limit_mms'].toString()) ?? 5.0;
    final bool isWide = MediaQuery.of(context).size.width > 950;

    final clientName = (_site['client_name'] ?? '').toString();
    final contractor = (_site['contractor_name'] ?? '').toString();
    final address = (_site['location_address'] ?? '').toString();

    final double soundPeak = soundMeters.isNotEmpty ? (_peakValues[soundMeters.first['id']] ?? 0.0) : 0.0;
    final double vibPeak = vibMeters.isNotEmpty ? (_peakValues[vibMeters.first['id']] ?? 0.0) : 0.0;
    final double liveLAeq = _calcLiveLAeq();
    final double liveL10 = _calcPercentile(_soundSpots, 10);
    final double liveL90 = _calcPercentile(_soundSpots, 90);

    final int mytHour = DateTime.now().toUtc().add(const Duration(hours: 8)).hour;
    final bool isNightSchedule = mytHour >= 19 || mytHour < 7;
    final double activeSoundLimit = isNightSchedule ? nightLimit : dbLimit;

    final breachBanner = _activeBreach == null
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF7F1D1D), Color(0xFF991B1B)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF87171), width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.amberAccent, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MBPJ LIMIT BREACH DETECTED - ${_activeBreach['label']}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Peak reading ${_activeBreach['value']} ${_activeBreach['unit']} recorded at ${_activeBreach['time']} MYT',
                        style: const TextStyle(color: Color(0xFFFECACA), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => setState(() => _activeBreach = null),
                  child: const Text('Acknowledge'),
                ),
              ],
            ),
          );

    final clientBanner = Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF131C2E), Color(0xFF18243A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _infoItem(Icons.business, 'Client', clientName.isNotEmpty ? clientName : 'Unassigned'),
              if (contractor.isNotEmpty) _infoItem(Icons.engineering, 'Contractor', contractor),
              _infoItem(Icons.verified_user, 'Permit', '${_site['mbpj_permit_no'] ?? 'N/A'}'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isNightSchedule ? const Color(0xFF312E81) : const Color(0xFF064E3B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isNightSchedule ? const Color(0xFF818CF8) : const Color(0xFF34D399),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isNightSchedule ? Icons.nights_stay : Icons.wb_sunny,
                      size: 13,
                      color: isNightSchedule ? const Color(0xFFA5B4FC) : const Color(0xFF6EE7B7),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isNightSchedule
                          ? 'ACTIVE NIGHT SCHEDULE ($nightLimit dBA)'
                          : 'ACTIVE DAY SCHEDULE ($dbLimit dBA)',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              _infoItem(Icons.vibration, 'Vib Limit', '$vibLimit mm/s'),
              if (address.isNotEmpty) _infoItem(Icons.pin_drop, 'Location', address),
            ],
          ),
          if (meters.isNotEmpty) ...[
            Divider(color: Colors.white.withValues(alpha: 0.08), height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: devices.map((d) {
                final ip = (d['device_ip'] ?? '').toString();
                final port = d['moxa_tcp_port']?.toString() ?? '';
                final ch = d['channel_no']?.toString() ?? '1';
                final isCam = d['device_type'] == 'cctv_camera';
                final endpoint = ip.isNotEmpty ? (isCam ? '$ip:$port (CH$ch)' : '$ip:$port') : 'Port $port';
                final online = _onlineStatus[d['id']] ?? false;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1120),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: online ? const Color(0xFF10B981) : const Color(0xFF334155),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: online ? const Color(0xFF34D399) : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Icon(
                        isCam
                            ? Icons.videocam
                            : (d['device_type'] == 'vibration_meter' ? Icons.vibration : Icons.graphic_eq),
                        size: 14,
                        color: online ? const Color(0xFF34D399) : const Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${d['device_label']} - $endpoint',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );

    final kpiStrip = Container(
      margin: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _kpiChip('LAeq (Energy Avg)', '${liveLAeq.toStringAsFixed(1)} dBA', const Color(0xFF2DD4BF)),
          _kpiChip('L10 (10% Peak)', '${liveL10.toStringAsFixed(1)} dBA', const Color(0xFF38BDF8)),
          _kpiChip('L90 (Background)', '${liveL90.toStringAsFixed(1)} dBA', const Color(0xFFA78BFA)),
          _kpiChip('Lmax (Max Noise)', '${soundPeak.toStringAsFixed(1)} dBA', const Color(0xFFFBBF24)),
          _kpiChip('Peak Vibration', '${vibPeak.toStringAsFixed(2)} mm/s', const Color(0xFF60A5FA)),
          _kpiChip(
            'Session Breaches',
            '$_sessionBreachCount',
            _sessionBreachCount > 0 ? const Color(0xFFF87171) : const Color(0xFF34D399),
          ),
        ],
      ),
    );

    final videoAndEventsPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (false) ...[
          const SizedBox.shrink(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var cam in cameras)
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.videocam, size: 16),
                  label: Text('${cam['device_label']} (Live)'),
                  onPressed: () {
                    setState(() {
                      _activeVideoUrl = '${ApiConfig.hlsBaseUrl}/${cam['stream_path']}/index.m3u8';
                      _activeVideoTitle = '${cam['device_label']} - LIVE';
                      _loadCloudClips(cam['stream_path']);
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (false) Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161F30),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.cloud_done, color: Colors.tealAccent, size: 19),
                  SizedBox(width: 8),
                  Text('Cloud CCTV Playback (30-Day Archive)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 8),
              if (_cloudClips.isEmpty)
                const Text(
                  'No recorded MP4 clips yet. Ready for Dahua NVR RTSP stream binding.',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                )
              else
                ..._cloudClips.map((clip) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.play_circle_outline, color: Colors.tealAccent),
                      title: Text(clip['filename']),
                      trailing: const Text('PLAY', style: TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
                      onTap: () {
                        setState(() {
                          _activeVideoUrl = '${ApiConfig.recordingsBaseUrl}${clip['url']}';
                          _activeVideoTitle = 'ARCHIVE: ${clip['filename']}';
                        });
                      },
                    )),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161F30),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.bolt, color: Colors.amberAccent, size: 18),
                      SizedBox(width: 6),
                      Text('Live Telemetry Stream Feed (MYT)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Text(
                    '${_liveEvents.length} packets',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_liveEvents.isEmpty)
                const Text(
                  'Listening for incoming 5-second Moxa packets...',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                )
              else
                SizedBox(
                  height: 190,
                  child: ListView.separated(
                    itemCount: _liveEvents.length,
                    separatorBuilder: (_, _) => Divider(color: Colors.white.withValues(alpha: 0.05), height: 8),
                    itemBuilder: (_, idx) {
                      final ev = _liveEvents[idx];
                      final bool ex = ev['exceeded'] == true;
                      return Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ex ? Colors.redAccent : const Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            ev['time'],
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontFamily: 'monospace'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              ev['label'],
                              style: const TextStyle(color: Colors.white, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: ex ? Colors.redAccent.withValues(alpha: 0.2) : const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: ex ? Colors.redAccent : Colors.white12),
                            ),
                            child: Text(
                              '${ev['value']} ${ev['unit']}',
                              style: TextStyle(
                                color: ex ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7),
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    final telemetryPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (meters.isNotEmpty)
          Responsive.isCompact(context)
              ? Column(
                  children: meters.map((m) {
                    final bool isSound = m['device_type'] == 'sound_meter';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TelemetryGaugeWidget(
                        label: m['device_label'],
                        value: _liveValues[m['id']] ?? 0.0,
                        limit: isSound ? activeSoundLimit : vibLimit,
                        maxScale: isSound ? 120.0 : 20.0,
                        unit: isSound ? 'dBA' : 'mm/s',
                        isOnline: _onlineStatus[m['id']] ?? false,
                      ),
                    );
                  }).toList(),
                )
              : Row(
                  children: meters.map((m) {
                    final bool isSound = m['device_type'] == 'sound_meter';
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: TelemetryGaugeWidget(
                          label: m['device_label'],
                          value: _liveValues[m['id']] ?? 0.0,
                          limit: isSound ? activeSoundLimit : vibLimit,
                          maxScale: isSound ? 120.0 : 20.0,
                          unit: isSound ? 'dBA' : 'mm/s',
                          isOnline: _onlineStatus[m['id']] ?? false,
                        ),
                      ),
                    );
                  }).toList(),
                ),
        const SizedBox(height: 14),
        _buildLiveChartCard(
          title: 'Real-Time Sound Level Trend (dBA)',
          subtitle: 'LAeq: ${liveLAeq.toStringAsFixed(1)} dBA  |  Limit: ${activeSoundLimit.toStringAsFixed(0)} dBA',
          spots: _soundSpots,
          lineColor: const Color(0xFF10B981),
          limitValue: activeSoundLimit,
          unit: 'dBA',
          emptyText: 'Waiting for Moxa NPort sound meter stream...',
        ),
        const SizedBox(height: 14),
        _buildLiveChartCard(
          title: 'Real-Time Vibration Trend (mm/s PPV)',
          subtitle: 'Peak PPV: ${vibPeak.toStringAsFixed(2)} mm/s  |  Limit: ${vibLimit.toStringAsFixed(1)} mm/s',
          spots: _vibSpots,
          lineColor: const Color(0xFF38BDF8),
          limitValue: vibLimit,
          unit: 'mm/s',
          emptyText: 'Waiting for Moxa NPort vibration sensor stream...',
        ),
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFF090E1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_site['site_name'] ?? 'Site Monitor', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text(
              '${clientName.isNotEmpty ? '$clientName - ' : ''}MBPJ Permit: ${_site['mbpj_permit_no'] ?? 'N/A'}',
              style: const TextStyle(fontSize: 11, color: Colors.tealAccent),
            ),
          ],
        ),
        actions: [
          if (Responsive.isCompact(context)) ...[
            IconButton(
              tooltip: 'Customize & Cloud',
              icon: const Icon(Icons.tune, color: Colors.tealAccent, size: 20),
              onPressed: () async {
                final changed = await showDialog<bool>(
                  context: context,
                  builder: (_) => SiteCustomizerDialog(site: _site),
                );
                if (changed == true) _reloadSite();
              },
            ),
            IconButton(
              tooltip: 'Refresh Site',
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: _reloadSite,
            ),
            IconButton(
              tooltip: 'Report Date',
              icon: const Icon(Icons.calendar_month, color: Color(0xFF2DD4BF), size: 20),
              onPressed: _pickReportDate,
            ),
            PopupMenuButton<String>(
              tooltip: 'Export Reports',
              icon: const Icon(Icons.more_vert),
              onSelected: (val) {
                if (val == 'pdf_sound' && !_exportingPdf) _handleExportPdf(reportType: 'sound');
                if (val == 'pdf_vib' && !_exportingPdf) _handleExportPdf(reportType: 'vibration');
                if (val == 'pdf_all' && !_exportingPdf) _handleExportPdf(reportType: 'all');
                if (val == 'xlsx_sound' && !_exportingExcel) _handleExportExcel(reportType: 'sound');
                if (val == 'xlsx_vib' && !_exportingExcel) _handleExportExcel(reportType: 'vibration');
                if (val == 'xlsx_all' && !_exportingExcel) _handleExportExcel(reportType: 'all');
                if (val == 'magic_link' && !_sharingMagicLink) _handleShareMagicLink();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'pdf_sound', child: Row(children: [Icon(Icons.volume_up, size: 18, color: Colors.tealAccent), SizedBox(width: 8), Text('PDF: Sound Meter (dBA)')])),
                PopupMenuItem(value: 'pdf_vib', child: Row(children: [Icon(Icons.vibration, size: 18, color: Colors.amberAccent), SizedBox(width: 8), Text('PDF: Vibration Meter (mm/s)')])),
                PopupMenuItem(value: 'pdf_all', child: Row(children: [Icon(Icons.picture_as_pdf, size: 18, color: Colors.cyanAccent), SizedBox(width: 8), Text('PDF: Combined Report')])),
                PopupMenuDivider(),
                PopupMenuItem(value: 'xlsx_sound', child: Row(children: [Icon(Icons.table_view, size: 18, color: Colors.greenAccent), SizedBox(width: 8), Text('Excel: Sound Meter (dBA)')])),
                PopupMenuItem(value: 'xlsx_vib', child: Row(children: [Icon(Icons.table_view, size: 18, color: Colors.orangeAccent), SizedBox(width: 8), Text('Excel: Vibration Meter (mm/s)')])),
                PopupMenuItem(value: 'xlsx_all', child: Row(children: [Icon(Icons.table_view, size: 18, color: Colors.lightGreenAccent), SizedBox(width: 8), Text('Excel: Combined Workbook')])),
                PopupMenuDivider(),
                PopupMenuItem(value: 'magic_link', child: Row(children: [Icon(Icons.link, size: 18, color: Colors.cyanAccent), SizedBox(width: 8), Text('Share Client Magic Link')])),
              ],
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('Customize & Cloud'),
                onPressed: () async {
                  final changed = await showDialog<bool>(
                    context: context,
                    builder: (_) => SiteCustomizerDialog(site: _site),
                  );
                  if (changed == true) _reloadSite();
                },
              ),
            ),
            IconButton(
              tooltip: 'Multi-Day Range Report (PDF / Excel)',
              icon: const Icon(Icons.date_range, color: Color(0xFF38BDF8)),
              onPressed: _openMultiDayReportDialog,
            ),
            IconButton(
              tooltip: 'Calibration Certificates & Serial Numbers',
              icon: const Icon(Icons.verified_outlined, color: Color(0xFF2DD4BF)),
              onPressed: _openCalibrationDialog,
            ),
            IconButton(tooltip: 'Refresh Site', icon: const Icon(Icons.refresh), onPressed: _reloadSite),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: const Color(0xFF1E293B),
                  side: const BorderSide(color: Color(0xFF334155)),
                ),
                icon: const Icon(Icons.calendar_month, size: 16, color: Color(0xFF2DD4BF)),
                label: Text(_displayDate(_selectedReportDate)),
                onPressed: _pickReportDate,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: PopupMenuButton<String>(
                enabled: !_exportingPdf,
                onSelected: (type) => _handleExportPdf(reportType: type),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'sound', child: Row(children: [Icon(Icons.volume_up, size: 18, color: Color(0xFF2DD4BF)), SizedBox(width: 8), Text('Sound Level PDF (dBA)')])),
                  PopupMenuItem(value: 'vibration', child: Row(children: [Icon(Icons.vibration, size: 18, color: Color(0xFFFBBF24)), SizedBox(width: 8), Text('Vibration PDF (mm/s)')])),
                  PopupMenuItem(value: 'all', child: Row(children: [Icon(Icons.picture_as_pdf, size: 18, color: Colors.white70), SizedBox(width: 8), Text('Combined MBPJ PDF')])),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _exportingPdf
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.picture_as_pdf, size: 16, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(_exportingPdf ? 'Generating...' : 'Export PDF', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_drop_down, size: 18, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: PopupMenuButton<String>(
                enabled: !_exportingExcel,
                onSelected: (type) => _handleExportExcel(reportType: type),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'sound', child: Row(children: [Icon(Icons.volume_up, size: 18, color: Color(0xFF4ADE80)), SizedBox(width: 8), Text('Sound Meter Excel (.xlsx)')])),
                  PopupMenuItem(value: 'vibration', child: Row(children: [Icon(Icons.vibration, size: 18, color: Color(0xFFFBBF24)), SizedBox(width: 8), Text('Vibration Meter Excel (.xlsx)')])),
                  PopupMenuItem(value: 'all', child: Row(children: [Icon(Icons.table_view, size: 18, color: Colors.white70), SizedBox(width: 8), Text('Combined Excel Workbook')])),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15803D),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _exportingExcel
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.table_view, size: 16, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(_exportingExcel ? 'Exporting...' : 'Export Excel', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_drop_down, size: 18, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            breachBanner,
            clientBanner,
            kpiStrip,
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: videoAndEventsPanel),
                  const SizedBox(width: 18),
                  Expanded(flex: 6, child: telemetryPanel),
                ],
              )
            else
              Column(
                children: [
                  videoAndEventsPanel,
                  const SizedBox(height: 16),
                  telemetryPanel,
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _kpiChip(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF161F30),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(color: accent, fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveChartCard({
    required String title,
    required String subtitle,
    required List<FlSpot> spots,
    required Color lineColor,
    required double limitValue,
    required String unit,
    required String emptyText,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161F30),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
              Text(subtitle, style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 165,
            child: spots.isEmpty
                ? Center(child: Text(emptyText, style: const TextStyle(color: Colors.white54, fontSize: 12)))
                : LineChart(
                    LineChartData(
                      lineTouchData: LineTouchData(
                        handleBuiltInTouches: true,
                        touchTooltipData: LineTouchTooltipData(
                          fitInsideHorizontally: true,
                          getTooltipColor: (_) => const Color(0xFF0F172A),
                          getTooltipItems: (touchedSpots) => touchedSpots
                              .map(
                                (s) => LineTooltipItem(
                                  '${s.y.toStringAsFixed(2)} $unit',
                                  TextStyle(color: lineColor, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => const FlLine(color: Colors.white10, strokeWidth: 1),
                      ),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: limitValue,
                            color: Colors.redAccent.withValues(alpha: 0.8),
                            strokeWidth: 1.5,
                            dashArray: [6, 4],
                            label: HorizontalLineLabel(
                              show: true,
                              alignment: Alignment.topRight,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold),
                              labelResolver: (_) => 'LIMIT ${limitValue.toStringAsFixed(1)} $unit',
                            ),
                          ),
                        ],
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 36,
                            getTitlesWidget: (v, _) => Text(
                              v.toStringAsFixed(0),
                              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                            ),
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          color: lineColor,
                          barWidth: 3,
                          dotData: FlDotData(
                            show: true,
                            checkToShowDot: (spot, barData) =>
                                barData.spots.isNotEmpty && spot == barData.spots.last,
                            getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                              radius: 4.5,
                              color: spot.y > limitValue ? Colors.redAccent : lineColor,
                              strokeWidth: 2,
                              strokeColor: Colors.white,
                            ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              colors: [lineColor.withValues(alpha: 0.32), lineColor.withValues(alpha: 0.0)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _infoItem(IconData icon, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: const Color(0xFF2DD4BF)),
        const SizedBox(width: 6),
        Text('$label: ', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}










