import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/api_config.dart';
import '../../core/responsive.dart';
import '../../services/api_service.dart';

class SiteCustomizerDialog extends StatefulWidget {
  final Map<String, dynamic> site;
  const SiteCustomizerDialog({super.key, required this.site});

  @override
  State<SiteCustomizerDialog> createState() => _SiteCustomizerDialogState();
}

class _SiteCustomizerDialogState extends State<SiteCustomizerDialog> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late TextEditingController _nameCtrl;
  late TextEditingController _dayDbCtrl;
  late TextEditingController _nightDbCtrl;
  late TextEditingController _vibCtrl;

  final _tgTokenCtrl = TextEditingController();
  final _tgChatCtrl = TextEditingController();
  final _webhookCtrl = TextEditingController();
  final _cooldownCtrl = TextEditingController(text: '5');
  bool _alertsEnabled = true;

  bool _saving = false;
  List _archives = [];
  List _activePorts = [];
  Map? _storageInfo;

  static const _doePresets = [
    {'name': 'Noise Sensitive (Hospital/School)', 'day': '50', 'night': '40', 'vib': '3.0'},
    {'name': 'Suburban Residential', 'day': '55', 'night': '45', 'vib': '3.0'},
    {'name': 'Urban Residential / Mixed', 'day': '60', 'night': '50', 'vib': '5.0'},
    {'name': 'Commercial (MBPJ Standard)', 'day': '65', 'night': '55', 'vib': '5.0'},
    {'name': 'Industrial Zone', 'day': '70', 'night': '60', 'vib': '15.0'},
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _nameCtrl = TextEditingController(text: (widget.site['site_name'] ?? '').toString());
    _dayDbCtrl = TextEditingController(text: (widget.site['db_day_limit'] ?? 65).toString());
    _nightDbCtrl = TextEditingController(text: (widget.site['db_night_limit'] ?? 55).toString());
    _vibCtrl = TextEditingController(text: (widget.site['vib_limit_mms'] ?? 5.0).toString());
    _loadAllData();
  }

  Future _buildHeaders() async {
    final token = await ApiService.getToken();
    final h = <String, String>{'Content-Type': 'application/json'};
    if (token != null) h['Authorization'] = 'Bearer $token';
    return h;
  }

  Future _loadAllData() async {
    final h = await _buildHeaders();
    try {
      final archRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/cloud-archives'), headers: h);
      if (archRes.statusCode == 200 && mounted) {
        final data = jsonDecode(archRes.body);
        setState(() {
          _archives = data['archives'] ?? [];
          _activePorts = data['activePorts'] ?? [];
        });
      }
    } catch (_) {}

    try {
      final stRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/system/storage'), headers: h);
      if (stRes.statusCode == 200 && mounted) {
        setState(() => _storageInfo = jsonDecode(stRes.body));
      }
    } catch (_) {}

    try {
      final alRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/sites/${widget.site['id']}/alerts'), headers: h);
      if (alRes.statusCode == 200 && mounted) {
        final al = jsonDecode(alRes.body);
        setState(() {
          _tgTokenCtrl.text = (al['telegram_bot_token'] ?? '').toString();
          _tgChatCtrl.text = (al['telegram_chat_id'] ?? '').toString();
          _webhookCtrl.text = (al['webhook_url'] ?? '').toString();
          _cooldownCtrl.text = (al['cooldown_minutes'] ?? 5).toString();
          _alertsEnabled = (al['alerts_enabled'] ?? 1) == 1;
        });
      }
    } catch (_) {}
  }

  Future _saveAll() async {
    setState(() => _saving = true);
    final h = await _buildHeaders();
    try {
      await http.put(
        Uri.parse('${ApiConfig.baseUrl}/sites/${widget.site['id']}/settings'),
        headers: h,
        body: jsonEncode({
          'site_name': _nameCtrl.text.trim(),
          'db_day_limit': double.tryParse(_dayDbCtrl.text.trim()),
          'db_night_limit': double.tryParse(_nightDbCtrl.text.trim()),
          'vib_limit_mms': double.tryParse(_vibCtrl.text.trim()),
        }),
      );
      await http.put(
        Uri.parse('${ApiConfig.baseUrl}/sites/${widget.site['id']}/alerts'),
        headers: h,
        body: jsonEncode({
          'telegram_bot_token': _tgTokenCtrl.text.trim(),
          'telegram_chat_id': _tgChatCtrl.text.trim(),
          'webhook_url': _webhookCtrl.text.trim(),
          'cooldown_minutes': int.tryParse(_cooldownCtrl.text.trim()) ?? 5,
          'alerts_enabled': _alertsEnabled,
        }),
      );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future _sendTestAlert() async {
    final h = await _buildHeaders();
    await http.put(
      Uri.parse('${ApiConfig.baseUrl}/sites/${widget.site['id']}/alerts'),
      headers: h,
      body: jsonEncode({
        'telegram_bot_token': _tgTokenCtrl.text.trim(),
        'telegram_chat_id': _tgChatCtrl.text.trim(),
        'webhook_url': _webhookCtrl.text.trim(),
        'cooldown_minutes': int.tryParse(_cooldownCtrl.text.trim()) ?? 5,
        'alerts_enabled': _alertsEnabled,
      }),
    );
    final res = await http.post(Uri.parse('${ApiConfig.baseUrl}/sites/${widget.site['id']}/alerts/test'), headers: h);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.statusCode == 200 ? 'Test alert sent via Telegram / Webhook!' : 'Configure Telegram Token & Chat ID first.')),
      );
    }
  }

  Future _editOrAddSensor([Map? dev]) async {
    final isEdit = dev != null;
    final labelCtrl = TextEditingController(text: dev?['device_label']?.toString() ?? '');
    final portCtrl = TextEditingController(text: dev?['moxa_tcp_port']?.toString() ?? '5005');
    final ipCtrl = TextEditingController(text: dev?['device_ip']?.toString() ?? '0.0.0.0');
    String type = dev?['device_type']?.toString() ?? 'sound_meter';

    final saved = await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final isMobile = Responsive.isMobile(ctx);
          return AlertDialog(
            insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 40, vertical: 24),
            backgroundColor: const Color(0xFF161F30),
            title: Text(isEdit ? 'Customize Sensor & Port' : 'Add Auto-Sync Port', style: TextStyle(fontSize: isMobile ? 17 : 20)),
            content: SizedBox(
              width: isMobile ? Responsive.width(ctx) * 0.92 : 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton(
                      segments: const [
                        ButtonSegment(value: 'sound_meter', label: Text('Sound'), icon: Icon(Icons.volume_up, size: 16)),
                        ButtonSegment(value: 'vibration_meter', label: Text('Vibration'), icon: Icon(Icons.vibration, size: 16)),
                      ],
                      selected: {type},
                      onSelectionChanged: (s) => setLocal(() => type = s.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Sensor Label', border: OutlineInputBorder())),
                    const SizedBox(height: 12),
                    TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'VPS TCP Port (5001–5100)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'Moxa NPort IP / Note', border: OutlineInputBorder())),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  final port = int.tryParse(portCtrl.text.trim()) ?? 5005;
                  final h = await _buildHeaders();
                  final body = jsonEncode({
                    'site_id': widget.site['id'],
                    'device_label': labelCtrl.text.trim().isEmpty
                        ? (type == 'sound_meter' ? 'Sound Meter ($port)' : 'Vibration Meter ($port)')
                        : labelCtrl.text.trim(),
                    'device_type': type,
                    'moxa_tcp_port': port,
                    'device_ip': ipCtrl.text.trim(),
                  });
                  if (isEdit) {
                    await http.put(Uri.parse('${ApiConfig.baseUrl}/devices/${dev['id']}'), headers: h, body: body);
                  } else {
                    await http.post(Uri.parse('${ApiConfig.baseUrl}/provision/devices'), headers: h, body: body);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Save Port'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  Future _downloadFile(String url, String filename) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode == 200) {
      final dir = Platform.isAndroid
          ? Directory('/storage/emulated/0/Download/MBPJ_Cloud_Archives')
          : Directory('${Platform.environment['USERPROFILE'] ?? '.'}\\Downloads\\MBPJ_Cloud_Archives');
      dir.createSync(recursive: true);
      final file = File('${dir.path}/$filename');
      await file.writeAsBytes(res.bodyBytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to ${file.path}')));
      }
    }
  }

  Widget _responsiveInputs(bool isMobile, List children) {
    if (isMobile) {
      return Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }
    return Row(
      children: [
        for (int i = 0; i < children.length; i++) ...[
          Expanded(child: children[i]),
          if (i < children.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final screenW = Responsive.width(context);
    final screenH = Responsive.height(context);
    final devices = (widget.site['devices'] as List? ?? [])
        .where((d) => d['device_type'] == 'sound_meter' || d['device_type'] == 'vibration_meter')
        .toList();

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 32, vertical: isMobile ? 12 : 24),
      contentPadding: EdgeInsets.fromLTRB(isMobile ? 12 : 24, 12, isMobile ? 12 : 24, 8),
      backgroundColor: const Color(0xFF0F172A),
      title: Row(
        children: [
          const Icon(Icons.tune, color: Colors.tealAccent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isMobile ? 'Station & Cloud Control' : 'Station Control Center & Contabo VPS 30 Cloud',
              style: TextStyle(fontSize: isMobile ? 16 : 19),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(onPressed: () => Navigator.pop(context, false), icon: const Icon(Icons.close)),
        ],
      ),
      content: SizedBox(
        width: isMobile ? screenW * 0.96 : 740,
        height: isMobile ? screenH * 0.68 : 460,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              isScrollable: isMobile,
              tabAlignment: isMobile ? TabAlignment.start : TabAlignment.fill,
              labelColor: Colors.tealAccent,
              tabs: const [
                Tab(icon: Icon(Icons.gavel, size: 16), text: 'Limits'),
                Tab(icon: Icon(Icons.sensors, size: 16), text: 'TCP Ports'),
                Tab(icon: Icon(Icons.notifications_active, size: 16), text: 'Alerts'),
                Tab(icon: Icon(Icons.cloud_done, size: 16), text: 'VPS Cloud'),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Station / Project Name', border: OutlineInputBorder())),
                        const SizedBox(height: 12),
                        const Text('Malaysia DOE / MBPJ Land-Use Presets:', style: TextStyle(fontSize: 12.5, color: Colors.tealAccent, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _doePresets.map((p) => ActionChip(
                            label: Text('${p['name']} (${p['day']}/${p['night']})', style: TextStyle(fontSize: isMobile ? 11.5 : 13)),
                            onPressed: () => setState(() {
                              _dayDbCtrl.text = p['day']!;
                              _nightDbCtrl.text = p['night']!;
                              _vibCtrl.text = p['vib']!;
                            }),
                          )).toList(),
                        ),
                        const SizedBox(height: 14),
                        _responsiveInputs(isMobile, [
                          TextField(controller: _dayDbCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Day Limit 07:00–22:00 (dBA)', border: OutlineInputBorder())),
                          TextField(controller: _nightDbCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Night Limit 22:00–07:00 (dBA)', border: OutlineInputBorder())),
                          TextField(controller: _vibCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Vibration PPV Limit (mm/s)', border: OutlineInputBorder())),
                        ]),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Open Ports: ${_activePorts.join(', ')}', style: const TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
                            FilledButton.icon(icon: const Icon(Icons.add, size: 16), label: const Text('Add Port'), onPressed: () => _editOrAddSensor()),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ...devices.map((d) => Card(
                          color: const Color(0xFF161F30),
                          child: ListTile(
                            leading: Icon(d['device_type'] == 'sound_meter' ? Icons.volume_up : Icons.vibration, color: Colors.tealAccent),
                            title: Text('${d['device_label']}'),
                            subtitle: Text('Port: ${d['moxa_tcp_port']} • IP: ${d['device_ip'] ?? 'Any'}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: () => _editOrAddSensor(Map.from(d))),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                                  onPressed: () async {
                                    final nav = Navigator.of(context);
                                    final h = await _buildHeaders();
                                    await http.delete(Uri.parse('${ApiConfig.baseUrl}/devices/${d['id']}'), headers: h);
                                    if (mounted) nav.pop(true);
                                  },
                                ),
                              ],
                            ),
                          ),
                        )),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Real-Time Threshold Breach Alerts'),
                          subtitle: const Text('Instant Telegram / Webhook alerts when dBA or mm/s exceeds limits'),
                          value: _alertsEnabled,
                          onChanged: (v) => setState(() => _alertsEnabled = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(controller: _tgTokenCtrl, decoration: const InputDecoration(labelText: 'Telegram Bot Token (@BotFather)', border: OutlineInputBorder())),
                        const SizedBox(height: 10),
                        _responsiveInputs(isMobile, [
                          TextField(controller: _tgChatCtrl, decoration: const InputDecoration(labelText: 'Telegram Chat / Group ID', border: OutlineInputBorder())),
                          TextField(controller: _cooldownCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cooldown (mins)', border: OutlineInputBorder())),
                        ]),
                        const SizedBox(height: 10),
                        TextField(controller: _webhookCtrl, decoration: const InputDecoration(labelText: 'Optional Webhook URL', border: OutlineInputBorder())),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(icon: const Icon(Icons.send, size: 16), label: const Text('Send Test Alert Now'), onPressed: _sendTestAlert),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_storageInfo != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: const Color(0xFF161F30), borderRadius: BorderRadius.circular(12)),
                            child: Wrap(
                              spacing: 16,
                              runSpacing: 6,
                              children: [
                                Text('Disk: ${_storageInfo!['diskUsed']}/${_storageInfo!['diskTotal']} (${_storageInfo!['diskPercent']})', style: const TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
                                Text('Archives: ${_storageInfo!['archiveStorage']}', style: const TextStyle(color: Colors.white70)),
                                Text('DB Rows: ${_storageInfo!['hotTelemetryRows']}', style: const TextStyle(color: Colors.white70)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('Cloud CSV & ZIP Backups:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.tealAccent)),
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.folder_zip, size: 16),
                              label: const Text('Site ZIP'),
                              onPressed: () => _downloadFile(
                                '${ApiConfig.baseUrl}/sites/${widget.site['id']}/export-zip',
                                '${widget.site['site_name'].toString().toLowerCase().replaceAll(' ', '_')}_archive.zip',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ..._archives.take(8).map((a) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.cloud_done, color: Colors.lightBlueAccent, size: 18),
                          title: Text(a['filename'], overflow: TextOverflow.ellipsis),
                          subtitle: Text('${a['date']} • ${a['sizeKB']} KB'),
                          trailing: IconButton(
                            icon: const Icon(Icons.download, color: Colors.tealAccent),
                            onPressed: () => _downloadFile(a['url'], a['filename']),
                          ),
                        )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton.icon(
          icon: const Icon(Icons.save, size: 18),
          label: Text(_saving ? 'Saving...' : 'Save All'),
          onPressed: _saving ? null : _saveAll,
        ),
      ],
    );
  }
}
