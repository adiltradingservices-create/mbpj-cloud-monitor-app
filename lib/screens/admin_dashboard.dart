import '../features/admin/device_manager_screen.dart';
import '../features/admin/client_site_manager_dialog.dart';
import '../core/responsive.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../features/admin/provisioning_dialogs.dart';
import '../services/api_service.dart';
import '../services/telemetry_socket.dart';
import 'login_screen.dart';
import 'site_detail_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final TelemetrySocketService _socketService = TelemetrySocketService();
  StreamSubscription? _sub;

  List<dynamic> _sites = [];
  List<dynamic> _clients = [];
  bool _loading = true;
  String _searchQuery = '';
  bool _onlyBreaches = false;

  final Map<int, double> _latestSound = {};
  final Map<int, double> _latestVib = {};
  final Map<int, bool> _siteBreach = {};
  final Map<int, bool> _deviceOnline = {};

  @override
  void initState() {
    super.initState();
    _initData();
    _socketService.connect();
    _sub = _socketService.stream.listen((event) {
      if (!mounted) return;
      setState(() {
        final siteId = event['siteId'] as int?;
        final devId = event['deviceId'] as int?;
        final val = (event['value'] as num?)?.toDouble() ?? 0.0;
        final type = (event['deviceType'] ?? '').toString();
        final exceeded = event['exceeded'] == true;

        if (devId != null) _deviceOnline[devId] = true;
        if (siteId != null) {
          if (type == 'sound_meter') _latestSound[siteId] = val;
          if (type == 'vibration_meter') _latestVib[siteId] = val;
          if (exceeded) _siteBreach[siteId] = true;
        }
      });
    });
  }

  Future<void> _initData() async {
    setState(() => _loading = true);
    try {
      final sites = await ApiService.getSites();
      List<dynamic> clients = [];
      try {
        final overview = await ApiService.getAdminOverview();
        if (overview is Map && overview['clients'] is List) {
          clients = overview['clients'] as List<dynamic>;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _sites = sites;
        _clients = clients;
        for (var s in sites) {
          final devs = (s['devices'] as List<dynamic>? ?? []);
          for (var d in devs) {
            _deviceOnline[d['id']] = (d['is_online'] == 1 || d['is_online'] == true);
          }
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load admin data: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _socketService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int mytHour = DateTime.now().toUtc().add(const Duration(hours: 8)).hour;
    final bool isNightSchedule = mytHour >= 19 || mytHour < 7;

    int totalSensors = 0;
    int onlineSensors = 0;
    int activeBreaches = _siteBreach.values.where((b) => b).length;

    for (var s in _sites) {
      final devs = (s['devices'] as List<dynamic>? ?? []);
      for (var d in devs) {
        totalSensors++;
        if (_deviceOnline[d['id']] == true) onlineSensors++;
      }
    }

    final filteredSites = _sites.where((s) {
      final id = s['id'] as int;
      if (_onlyBreaches && _siteBreach[id] != true) return false;
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = (s['site_name'] ?? '').toString().toLowerCase();
      final client = (s['client_name'] ?? '').toString().toLowerCase();
      final permit = (s['mbpj_permit_no'] ?? '').toString().toLowerCase();
      return name.contains(q) || client.contains(q) || permit.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF090E1A),
      appBar: AppBar(
        titleSpacing: Responsive.isCompact(context) ? 8 : 16,
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF2DD4BF).withValues(alpha: 0.5)),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/app_logo.png', width: 26, height: 26, fit: BoxFit.cover)),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Admin Command Center',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Multi-Site Provisioning & Live Telemetry (UTC+8)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Devices & Moxa Troubleshooter',
            icon: const Icon(Icons.router, color: Colors.cyanAccent),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DeviceManagerScreen()),
              );
              _initData();
            },
          ),
          IconButton(
            tooltip: 'Manage Clients & Sites',
            icon: const Icon(Icons.hub, color: Color(0xFF2DD4BF)),
            onPressed: () async {
              final changed = await showClientSiteManagerDialog(context);
              if (changed == true) _initData();
            },
          ),
          IconButton(
            tooltip: 'Refresh Overview',
            icon: const Icon(Icons.refresh),
            onPressed: _initData,
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout, color: Color(0xFF94A3B8)),
            onPressed: () async {
              await ApiService.logout();
              if (!context.mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2DD4BF)))
          : RefreshIndicator(
              onRefresh: _initData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                              Icon(isNightSchedule ? Icons.nights_stay : Icons.wb_sunny, size: 13, color: Colors.white),
                              const SizedBox(width: 5),
                              Text(
                                isNightSchedule ? 'NIGHT MODE' : 'DAY MODE',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF38BDF8),
                            side: const BorderSide(color: Color(0xFF38BDF8)),
                          ),
                          icon: const Icon(Icons.person_add, size: 16),
                          label: const Text('+ Client'),
                          onPressed: () async {
                            final ok = await showCreateClientDialog(context);
                            if (ok == true) _initData();
                          },
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.add_business, size: 16),
                          label: const Text('+ Site'),
                          onPressed: () async {
                            final ok = await showAddSiteDialog(context);
                            if (ok == true) _initData();
                          },
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF2DD4BF),
                            side: const BorderSide(color: Color(0xFF2DD4BF)),
                          ),
                          icon: const Icon(Icons.edit_note, size: 17),
                          label: const Text('Manage & Link'),
                          onPressed: () async {
                            final changed = await showClientSiteManagerDialog(context);
                            if (changed == true) _initData();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _fleetKpi('Active Sites', '${_sites.length}', Icons.domain, const Color(0xFF38BDF8)),
                        if (_clients.isNotEmpty)
                          _fleetKpi('Client Accounts', '${_clients.length}', Icons.corporate_fare, const Color(0xFFA78BFA)),
                        _fleetKpi('Sensors Online', '$onlineSensors / $totalSensors', Icons.sensors, const Color(0xFF34D399)),
                        _fleetKpi(
                          'Active Breaches',
                          '$activeBreaches',
                          Icons.warning_amber_rounded,
                          activeBreaches > 0 ? const Color(0xFFF87171) : const Color(0xFF94A3B8),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Search project site, client, or MBPJ permit...',
                              hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                              prefixIcon: const Icon(Icons.search, color: Color(0xFF94A3B8), size: 19),
                              filled: true,
                              fillColor: const Color(0xFF161F30),
                              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                              ),
                            ),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilterChip(
                          selected: _onlyBreaches,
                          selectedColor: const Color(0xFF7F1D1D),
                          backgroundColor: const Color(0xFF161F30),
                          checkmarkColor: Colors.white,
                          label: Text(
                            'Breaches Only ($activeBreaches)',
                            style: TextStyle(
                              color: _onlyBreaches ? Colors.white : const Color(0xFFCBD5E1),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onSelected: (val) => setState(() => _onlyBreaches = val),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (filteredSites.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161F30),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: const Center(
                          child: Text(
                            'No construction sites match your current filter.',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final int cols = constraints.maxWidth > 1100
                              ? 3
                              : (constraints.maxWidth > 700 ? 2 : 1);
                          final double cardWidth =
                              (constraints.maxWidth - (cols - 1) * 14) / cols;

                          return Wrap(
                            spacing: 14,
                            runSpacing: 14,
                            children: filteredSites.map((site) {
                              return SizedBox(
                                width: cardWidth,
                                child: _buildSiteCard(site, isNightSchedule),
                              );
                            }).toList(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _fleetKpi(String label, String value, IconData icon, Color accent) {
    return Container(
      constraints: const BoxConstraints(minWidth: 165),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF161F30),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 19),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
              const SizedBox(height: 2),
              Text(value, style: TextStyle(color: accent, fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSiteCard(Map<String, dynamic> site, bool isNightSchedule) {
    final int siteId = site['id'] as int;
    final devices = (site['devices'] as List<dynamic>? ?? []);
    final bool hasBreach = _siteBreach[siteId] == true;
    final double dayLimit = double.tryParse(site['db_day_limit'].toString()) ?? 75.0;
    final double nightLimit = double.tryParse(site['db_night_limit'].toString()) ?? 65.0;
    final double vibLimit = double.tryParse(site['vib_limit_mms'].toString()) ?? 5.0;
    final double activeSoundLimit = isNightSchedule ? nightLimit : dayLimit;

    final int onlineCount = devices
        .where((d) => d['device_type'] != 'cctv_camera' && _deviceOnline[d['id']] == true)
        .length;
    final int sensorCount = devices.where((d) => d['device_type'] != 'cctv_camera').length;

    final double? liveDb = _latestSound[siteId];
    final double? liveVib = _latestVib[siteId];

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        setState(() => _siteBreach[siteId] = false);
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SiteDetailScreen(site: site)),
        );
        _initData();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: hasBreach
                ? [const Color(0xFF450A0A), const Color(0xFF1E1B2E)]
                : [const Color(0xFF161F30), const Color(0xFF111827)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hasBreach ? const Color(0xFFF87171) : Colors.white.withValues(alpha: 0.09),
            width: hasBreach ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    site['site_name'] ?? 'Unnamed Site',
                    style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: hasBreach
                        ? Colors.redAccent.withValues(alpha: 0.25)
                        : (onlineCount > 0 ? const Color(0xFF064E3B) : const Color(0xFF1E293B)),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: hasBreach
                          ? Colors.redAccent
                          : (onlineCount > 0 ? const Color(0xFF34D399) : const Color(0xFF475569)),
                    ),
                  ),
                  child: Text(
                    hasBreach ? 'LIMIT BREACH' : '$onlineCount/$sensorCount ONLINE',
                    style: TextStyle(
                      color: hasBreach
                          ? const Color(0xFFFCA5A5)
                          : (onlineCount > 0 ? const Color(0xFF6EE7B7) : const Color(0xFF94A3B8)),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${site['client_name'] ?? 'Client'} - Permit: ${site['mbpj_permit_no'] ?? 'N/A'}',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _metricBox(
                    'Sound (Limit ${activeSoundLimit.toStringAsFixed(0)} dBA)',
                    liveDb != null ? '${liveDb.toStringAsFixed(1)} dBA' : '-- dBA',
                    liveDb != null && liveDb > activeSoundLimit ? Colors.redAccent : const Color(0xFF2DD4BF),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _metricBox(
                    'Vibration (Limit ${vibLimit.toStringAsFixed(1)} mm/s)',
                    liveVib != null ? '${liveVib.toStringAsFixed(2)} mm/s' : '-- mm/s',
                    liveVib != null && liveVib > vibLimit ? Colors.redAccent : const Color(0xFF38BDF8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF38BDF8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.add_link, size: 15),
                  label: Text('Add Device (${devices.length})', style: const TextStyle(fontSize: 12)),
                  onPressed: () async {
                    final ok = await showAddDeviceDialog(
                      context,
                      siteId: siteId,
                      siteName: site['site_name'] ?? '',
                    );
                    if (ok == true) _initData();
                  },
                ),
                const Row(
                  children: [
                    Text('Open Telemetry', style: TextStyle(color: Color(0xFF2DD4BF), fontSize: 12, fontWeight: FontWeight.w600)),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 15, color: Color(0xFF2DD4BF)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: color, fontSize: 14.5, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}








