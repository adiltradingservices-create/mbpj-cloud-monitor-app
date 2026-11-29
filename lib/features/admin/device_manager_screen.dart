import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class DeviceManagerScreen extends StatefulWidget {
  const DeviceManagerScreen({super.key});

  @override
  State<DeviceManagerScreen> createState() => _DeviceManagerScreenState();
}

class _DeviceManagerScreenState extends State<DeviceManagerScreen> {
  bool _loading = true;
  List<dynamic> _devices = [];
  List<dynamic> _sites = [];
  int _suggestedPort = 5007;
  String _filter = 'all';
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() => _loading = true);
    try {
      final data = await ApiService.getManageDevices();
      if (!mounted) return;
      setState(() {
        _devices = (data['devices'] as List<dynamic>? ?? []);
        _sites = (data['sites'] as List<dynamic>? ?? []);
        _suggestedPort = (data['suggestedPort'] as num?)?.toInt() ?? 5007;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading devices: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<dynamic> get _filteredDevices {
    return _devices.where((d) {
      final isOnline = d['is_online'] == 1 || d['is_online'] == true;
      final type = (d['device_type'] ?? '').toString();
      if (_filter == 'online' && !isOnline) return false;
      if (_filter == 'offline' && isOnline) return false;
      if (_filter == 'sound_meter' && type != 'sound_meter') return false;
      if (_filter == 'vibration_meter' && type != 'vibration_meter') return false;
      if (_filter == 'cctv_camera' && !type.contains('camera')) return false;

      if (_search.trim().isNotEmpty) {
        final q = _search.toLowerCase();
        final label = (d['device_label'] ?? '').toString().toLowerCase();
        final site = (d['site_name'] ?? '').toString().toLowerCase();
        final port = (d['moxa_tcp_port'] ?? '').toString();
        if (!label.contains(q) && !site.contains(q) && !port.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _openLinkOrEditSheet({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    int? selectedSiteId = existing != null
        ? (existing['site_id'] as num?)?.toInt()
        : (_sites.isNotEmpty ? (_sites.first['id'] as num?)?.toInt() : null);
    bool createNewSite = false;
    final newSiteCtrl = TextEditingController();
    final labelCtrl = TextEditingController(text: existing?['device_label']?.toString() ?? '');
    String selectedType = existing?['device_type']?.toString() ?? 'sound_meter';
    if (selectedType == 'camera') selectedType = 'cctv_camera';
    final portCtrl = TextEditingController(
      text: existing?['moxa_tcp_port']?.toString() ?? _suggestedPort.toString(),
    );
    final rtspCtrl = TextEditingController(text: existing?['rtsp_url']?.toString() ?? '');
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isCamera = selectedType.contains('camera');
          final previewPort = int.tryParse(portCtrl.text.trim()) ?? _suggestedPort;

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(isEdit ? Icons.tune : Icons.add_link, color: Colors.cyanAccent),
                      const SizedBox(width: 10),
                      Text(
                        isEdit ? 'Modify & Reassign Device' : 'Link New Sensor / Camera',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white54),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Target Monitoring Site', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      if (!isEdit)
                        TextButton.icon(
                          onPressed: () => setModalState(() => createNewSite = !createNewSite),
                          icon: Icon(createNewSite ? Icons.list : Icons.add_business, size: 16, color: Colors.cyanAccent),
                          label: Text(
                            createNewSite ? 'Choose Existing Site' : '+ New Site',
                            style: const TextStyle(color: Colors.cyanAccent, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  if (createNewSite)
                    TextField(
                      controller: newSiteCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDeco('New Site Name (e.g. Sunway Site B)', Icons.location_city),
                    )
                  else
                    DropdownButtonFormField<int>(
                      initialValue: _sites.any((s) => (s['id'] as num).toInt() == selectedSiteId) ? selectedSiteId : null,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDeco('Select Site', Icons.business),
                      items: _sites.map((s) {
                        return DropdownMenuItem<int>(
                          value: (s['id'] as num).toInt(),
                          child: Text(s['site_name'].toString()),
                        );
                      }).toList(),
                      onChanged: (v) => setModalState(() => selectedSiteId = v),
                    ),
                  const SizedBox(height: 14),
                  const Text('Sensor / Device Type', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      _typeChoice('sound_meter', 'Sound (dBA)', Icons.volume_up, selectedType, (t) {
                        setModalState(() => selectedType = t);
                      }),
                      _typeChoice('vibration_meter', 'Vibration (mm/s)', Icons.vibration, selectedType, (t) {
                        setModalState(() => selectedType = t);
                      }),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: labelCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDeco(
                      isCamera ? 'Camera Label (e.g. Main Gate Cam)' : 'Sensor Label (e.g. Boundary Sound Meter)',
                      Icons.label_outline,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!isCamera) ...[
                    TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setModalState(() {}),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      decoration: _inputDeco('Moxa NPort TCP Port (e.g. $_suggestedPort)', Icons.settings_ethernet),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.router, color: Colors.cyanAccent, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Moxa TCP Client Target:\n217.15.162.79 : $previewPort',
                              style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.35),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy IP:Port',
                            icon: const Icon(Icons.copy, color: Colors.cyanAccent, size: 18),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: '217.15.162.79:$previewPort'));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Copied 217.15.162.79:$previewPort')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ] else
                    TextField(
                      controller: rtspCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDeco('RTSP URL (rtsp://user:pass@ip:554/...)', Icons.link),
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.cyanAccent.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Icon(isEdit ? Icons.save : Icons.link),
                      label: Text(
                        saving ? 'Applying...' : (isEdit ? 'Save Device Changes' : 'Link Device & Open Port'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              setModalState(() => saving = true);
                              try {
                                final portVal = isCamera ? null : int.tryParse(portCtrl.text.trim());
                                if (isEdit) {
                                  await ApiService.updateManageDevice(
                                    (existing['id'] as num).toInt(),
                                    siteId: selectedSiteId,
                                    deviceLabel: labelCtrl.text.trim(),
                                    deviceType: selectedType,
                                    moxaTcpPort: portVal,
                                    rtspUrl: isCamera ? rtspCtrl.text.trim() : null,
                                  );
                                } else {
                                  await ApiService.linkManageDevice(
                                    siteId: createNewSite ? null : selectedSiteId,
                                    newSiteName: createNewSite ? newSiteCtrl.text.trim() : null,
                                    deviceLabel: labelCtrl.text.trim(),
                                    deviceType: selectedType,
                                    moxaTcpPort: portVal,
                                    rtspUrl: isCamera ? rtspCtrl.text.trim() : null,
                                  );
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                                _loadDevices();
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(isEdit ? 'Device updated & synced' : 'Device linked & TCP port opened'),
                                    backgroundColor: Colors.teal,
                                  ),
                                );
                              } catch (e) {
                                setModalState(() => saving = false);
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
                                  );
                                }
                              }
                            },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openTroubleshooterSheet(Map<String, dynamic> device) {
    final devId = (device['id'] as num).toInt();
    Map<String, dynamic>? diagData;
    bool loadingDiag = true;
    bool injecting = false;
    String? errorMsg;

    Future<void> refreshDiag(StateSetter setModalState) async {
      setModalState(() {
        loadingDiag = true;
        errorMsg = null;
      });
      try {
        final res = await ApiService.troubleshootDevice(devId);
        setModalState(() {
          diagData = res;
          loadingDiag = false;
        });
      } catch (e) {
        setModalState(() {
          errorMsg = e.toString();
          loadingDiag = false;
        });
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        bool initialized = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (!initialized) {
              initialized = true;
              refreshDiag(setModalState);
            }

            final diag = diagData?['diagnostics'] as Map<String, dynamic>?;
            final recentFrames = (diag?['recentFrames'] as List<dynamic>? ?? []);
            final recentLogs = (diagData?['recentLogs'] as List<dynamic>? ?? []);
            final listening = diag?['listening'] == true;
            final connected = diag?['connected'] == true;
            final isCamera = (device['device_type'] ?? '').toString().contains('camera');

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.build_circle, color: Colors.amberAccent, size: 24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Field Troubleshooter',
                                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${device['site_name']} • ${device['device_label']}',
                                style: const TextStyle(color: Colors.white60, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Re-run Diagnostics',
                          icon: const Icon(Icons.refresh, color: Colors.cyanAccent),
                          onPressed: () => refreshDiag(setModalState),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (loadingDiag)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(color: Colors.cyanAccent),
                        ),
                      )
                    else if (errorMsg != null)
                      Text(errorMsg!, style: const TextStyle(color: Colors.redAccent))
                    else ...[
                      if (!isCamera) ...[
                        _diagCheckTile(
                          '1. VPS TCP Port ${device['moxa_tcp_port']} Listener',
                          listening ? 'Bound & listening on 0.0.0.0:${device['moxa_tcp_port']}' : 'Port not bound yet',
                          listening,
                        ),
                        const SizedBox(height: 8),
                        _diagCheckTile(
                          '2. Moxa NPort Client Socket',
                          connected
                              ? 'Connected from ${diag?['clientIp'] ?? 'Moxa'}'
                              : 'Waiting for Moxa NPort TCP Client connection',
                          connected,
                        ),
                        const SizedBox(height: 8),
                        _diagCheckTile(
                          '3. Serial Frame Parser (${diag?['frameCount'] ?? 0} frames)',
                          diag?['lastFrame'] != null
                              ? 'Last raw: "${diag!['lastFrame']}" → ${diag['lastParsed']}'
                              : 'No serial frames received since last server restart',
                          diag?['lastFrame'] != null,
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, color: Colors.cyanAccent, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  diagData?['moxaSetupHint']?.toString() ?? '',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.cyanAccent,
                              side: const BorderSide(color: Colors.cyanAccent),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: injecting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.cyanAccent),
                                  )
                                : const Icon(Icons.bolt),
                            label: Text(injecting ? 'Sending Test Packet...' : 'Inject Live Test Reading'),
                            onPressed: injecting
                                ? null
                                : () async {
                                    setModalState(() => injecting = true);
                                    try {
                                      final res = await ApiService.injectTestPacket(devId);
                                      await refreshDiag(setModalState);
                                      _loadDevices();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Injected ${res['injectedValue']} ${res['unit']} — dashboard & MySQL updated',
                                            ),
                                            backgroundColor: Colors.teal,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
                                        );
                                      }
                                    } finally {
                                      setModalState(() => injecting = false);
                                    }
                                  },
                          ),
                        ),
                      ],
                      if (recentFrames.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Last Raw Serial Frames (Lutron / ASCII)',
                          style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        ...recentFrames.map((f) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '• "${f['raw']}"  →  ${f['parsed']}',
                                style: const TextStyle(color: Colors.greenAccent, fontFamily: 'monospace', fontSize: 12),
                              ),
                            )),
                      ],
                      if (recentLogs.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Recent Database Telemetry Logs',
                          style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        ...recentLogs.map((l) {
                          final ex = l['is_exceeded'] == 1 || l['is_exceeded'] == true;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• ${l['metric_value']} ${l['unit']} ${ex ? "[BREACH]" : "[OK]"}  (${l['recorded_at']})',
                              style: TextStyle(
                                color: ex ? Colors.orangeAccent : Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDelete(Map<String, dynamic> device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Unlink & Delete Device?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Remove "${device['device_label']}" (TCP ${device['moxa_tcp_port'] ?? 'N/A'}) from ${device['site_name']}?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unlink Device'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ApiService.deleteManageDevice((device['id'] as num).toInt());
        _loadDevices();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Device unlinked & TCP listener closed')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
          );
        }
      }
    }
  }

  Widget _diagCheckTile(String title, String subtitle, bool passed) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: passed ? Colors.greenAccent.withValues(alpha: 0.4) : Colors.orangeAccent.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(
            passed ? Icons.check_circle : Icons.pending_actions,
            color: passed ? Colors.greenAccent : Colors.orangeAccent,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeChoice(String val, String label, IconData icon, String current, ValueChanged<String> onTap) {
    final selected = val == current;
    return ChoiceChip(
      avatar: Icon(icon, size: 16, color: selected ? Colors.black : Colors.white70),
      label: Text(label),
      selected: selected,
      selectedColor: Colors.cyanAccent,
      backgroundColor: const Color(0xFF1E293B),
      labelStyle: TextStyle(
        color: selected ? Colors.black : Colors.white,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => onTap(val),
    );
  }

  InputDecoration _inputDeco(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60, fontSize: 13),
      prefixIcon: Icon(icon, color: Colors.cyanAccent, size: 20),
      filled: true,
      fillColor: const Color(0xFF1E293B),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredDevices;
    final onlineCount = _devices.where((d) => d['is_online'] == 1 || d['is_online'] == true).length;

    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Devices & Moxa Troubleshooter', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Refresh Devices',
            icon: const Icon(Icons.refresh),
            onPressed: _loadDevices,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.cyanAccent.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_link),
        label: const Text('Link Device', style: TextStyle(fontWeight: FontWeight.bold)),
        onPressed: () => _openLinkOrEditSheet(),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            color: const Color(0xFF0F172A),
            child: Column(
              children: [
                Row(
                  children: [
                    _statBadge('Total', '${_devices.length}', Colors.cyanAccent),
                    const SizedBox(width: 8),
                    _statBadge('Online', '$onlineCount', Colors.greenAccent),
                    const SizedBox(width: 8),
                    _statBadge('Offline', '${_devices.length - onlineCount}', Colors.orangeAccent),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search sensor, site, or TCP port...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 20),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFF1E293B),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('all', 'All'),
                      _filterChip('online', 'Online'),
                      _filterChip('offline', 'Offline'),
                      _filterChip('sound_meter', 'Sound'),
                      _filterChip('vibration_meter', 'Vibration'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Colors.cyanAccent))
                : filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching devices found.\nTap "+ Link Device" to add one.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadDevices,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                          itemCount: filtered.length,
                          itemBuilder: (ctx, i) {
                            final d = filtered[i] as Map<String, dynamic>;
                            final isOnline = d['is_online'] == 1 || d['is_online'] == true;
                            final type = (d['device_type'] ?? '').toString();
                            final isSound = type == 'sound_meter';
                            final isVib = type == 'vibration_meter';
                            final lastVal = d['last_value'];
                            final unit = d['last_unit'] ?? (isSound ? 'dBA' : (isVib ? 'mm/s' : ''));

                            return Card(
                              color: const Color(0xFF0F172A),
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: isOnline
                                      ? Colors.greenAccent.withValues(alpha: 0.35)
                                      : Colors.white12,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: isOnline
                                              ? Colors.greenAccent.withValues(alpha: 0.15)
                                              : Colors.orangeAccent.withValues(alpha: 0.15),
                                          child: Icon(
                                            isSound
                                                ? Icons.volume_up
                                                : (isVib ? Icons.vibration : Icons.videocam),
                                            color: isOnline ? Colors.greenAccent : Colors.orangeAccent,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                d['device_label']?.toString() ?? 'Sensor',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              Text(
                                                '${d['site_name']}  •  ${d['moxa_tcp_port'] != null ? 'TCP ${d['moxa_tcp_port']}' : 'RTSP'}',
                                                style: const TextStyle(color: Colors.white60, fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isOnline
                                                ? Colors.greenAccent.withValues(alpha: 0.15)
                                                : Colors.orangeAccent.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            isOnline ? 'ONLINE' : 'OFFLINE',
                                            style: TextStyle(
                                              color: isOnline ? Colors.greenAccent : Colors.orangeAccent,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Text(
                                          double.tryParse(lastVal?.toString() ?? '') != null
                                              ? 'Latest: ${double.parse(lastVal.toString()).toStringAsFixed(2)} $unit'
                                              : 'Latest: No telemetry yet',
                                          style: const TextStyle(color: Colors.cyanAccent, fontSize: 13, fontWeight: FontWeight.w600),
                                        ),
                                        const Spacer(),
                                        Text(
                                          isSound
                                              ? 'Limit: ${d['db_day_limit']}/${d['db_night_limit']} dBA'
                                              : (isVib ? 'Limit: ${d['vib_limit_mms']} mm/s' : 'Live Stream'),
                                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                    const Divider(color: Colors.white12, height: 20),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: Colors.amberAccent,
                                              side: BorderSide(color: Colors.amberAccent.withValues(alpha: 0.5)),
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                            ),
                                            icon: const Icon(Icons.build_circle_outlined, size: 17),
                                            label: const Text('Troubleshoot', style: TextStyle(fontSize: 12)),
                                            onPressed: () => _openTroubleshooterSheet(d),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: Colors.cyanAccent,
                                              side: BorderSide(color: Colors.cyanAccent.withValues(alpha: 0.5)),
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                            ),
                                            icon: const Icon(Icons.edit_outlined, size: 17),
                                            label: const Text('Modify', style: TextStyle(fontSize: 12)),
                                            onPressed: () => _openLinkOrEditSheet(existing: d),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          tooltip: 'Unlink Device',
                                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                          onPressed: () => _confirmDelete(d),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _statBadge(String label, String val, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String key, String label) {
    final active = _filter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        selectedColor: Colors.cyanAccent,
        backgroundColor: const Color(0xFF1E293B),
        labelStyle: TextStyle(
          color: active ? Colors.black : Colors.white70,
          fontSize: 12,
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
        ),
        onSelected: (_) => setState(() => _filter = key),
      ),
    );
  }
}
