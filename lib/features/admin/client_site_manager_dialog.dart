import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/api_config.dart';
import '../../services/api_service.dart';

Future<bool?> showClientSiteManagerDialog(BuildContext context, {int initialTab = 0}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _ClientSiteManagerDialog(initialTab: initialTab),
  );
}

class _ClientSiteManagerDialog extends StatefulWidget {
  final int initialTab;
  const _ClientSiteManagerDialog({this.initialTab = 0});

  @override
  State<_ClientSiteManagerDialog> createState() => _ClientSiteManagerDialogState();
}

class _ClientSiteManagerDialogState extends State<_ClientSiteManagerDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  bool _loading = true;
  bool _changed = false;
  String? _error;
  List<dynamic> _clients = [];
  List<dynamic> _sites = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
    _loadOverview();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future _headers() async {
    final token = await ApiService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/manage/overview'),
        headers: Map<String, String>.from(await _headers()),
      );
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}: ${res.body}');
      }
      final body = jsonDecode(res.body) as Map;
      setState(() {
        _clients = List<dynamic>.from(body['clients'] ?? []);
        _sites = List<dynamic>.from(body['sites'] ?? []);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _editClient(Map client) async {
    final companyCtrl = TextEditingController(text: client['company_name']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: client['email']?.toString() ?? '');
    final passCtrl = TextEditingController();
    bool isActive = (client['is_active'] ?? 1) == 1;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: Text('Edit Client #${client['id']}', style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: companyCtrl,
                  decoration: const InputDecoration(labelText: 'Company Name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'Login Email'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password (leave blank to keep)',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Account Active', style: TextStyle(color: Colors.white)),
                  value: isActive,
                  onChanged: (v) => setLocal(() => isActive = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
              onPressed: () async {
                final res = await http.put(
                  Uri.parse('${ApiConfig.baseUrl}/manage/clients/${client['id']}'),
                  headers: Map<String, String>.from(await _headers()),
                  body: jsonEncode({
                    'company_name': companyCtrl.text.trim(),
                    'email': emailCtrl.text.trim(),
                    'password': passCtrl.text.trim(),
                    'is_active': isActive ? 1 : 0,
                  }),
                );
                if (ctx.mounted) Navigator.pop(ctx, res.statusCode == 200);
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      _changed = true;
      await _loadOverview();
    }
  }

  Future<void> _deleteClient(Map client) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Delete Client Account?', style: TextStyle(color: Colors.redAccent)),
        content: Text(
          'Remove "${client['company_name']}" (${client['email']})? Linked sites will stay active and become unassigned.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Client'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/manage/clients/${client['id']}'),
      headers: Map<String, String>.from(await _headers()),
    );
    if (res.statusCode == 200) {
      _changed = true;
      await _loadOverview();
    }
  }

  Future<void> _editSite(Map site) async {
    final nameCtrl = TextEditingController(text: site['site_name']?.toString() ?? '');
    final permitCtrl = TextEditingController(text: site['mbpj_permit_no']?.toString() ?? '');
    final contractorCtrl = TextEditingController(text: site['contractor_name']?.toString() ?? '');
    final addrCtrl = TextEditingController(text: site['location_address']?.toString() ?? '');
    final dayCtrl = TextEditingController(text: (site['db_day_limit'] ?? 75).toString());
    final nightCtrl = TextEditingController(text: (site['db_night_limit'] ?? 65).toString());
    final vibCtrl = TextEditingController(text: (site['vib_limit_mms'] ?? 5.0).toString());

    int? selectedClientId = site['client_id'] == null ? null : (site['client_id'] as num).toInt();
    if (selectedClientId != null && !_clients.any((c) => (c['id'] as num).toInt() == selectedClientId)) {
      selectedClientId = null;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: Text('Edit & Link Site #${site['id']}', style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int?>(
                  initialValue: selectedClientId,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: const InputDecoration(labelText: 'Linked Client Account'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('-- Unassigned (Admin Only) --')),
                    ..._clients.map((c) => DropdownMenuItem<int?>(
                          value: (c['id'] as num).toInt(),
                          child: Text('${c['company_name']} (${c['email']})', overflow: TextOverflow.ellipsis),
                        )),
                  ],
                  onChanged: (v) => setLocal(() => selectedClientId = v),
                ),
                const SizedBox(height: 10),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Site Name')),
                const SizedBox(height: 8),
                TextField(controller: permitCtrl, decoration: const InputDecoration(labelText: 'MBPJ Permit No')),
                const SizedBox(height: 8),
                TextField(controller: contractorCtrl, decoration: const InputDecoration(labelText: 'Contractor Name')),
                const SizedBox(height: 8),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Location Address')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Day dBA'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: nightCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Night dBA'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: vibCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Vib mm/s'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
              onPressed: () async {
                final matchedClient = _clients.where((c) => (c['id'] as num).toInt() == selectedClientId).toList();
                final res = await http.put(
                  Uri.parse('${ApiConfig.baseUrl}/manage/sites/${site['id']}'),
                  headers: Map<String, String>.from(await _headers()),
                  body: jsonEncode({
                    'site_name': nameCtrl.text.trim(),
                    'client_id': selectedClientId,
                    'client_name': matchedClient.isNotEmpty ? matchedClient.first['company_name'] : '',
                    'mbpj_permit_no': permitCtrl.text.trim(),
                    'contractor_name': contractorCtrl.text.trim(),
                    'location_address': addrCtrl.text.trim(),
                    'db_day_limit': double.tryParse(dayCtrl.text) ?? 75.0,
                    'db_night_limit': double.tryParse(nightCtrl.text) ?? 65.0,
                    'vib_limit_mms': double.tryParse(vibCtrl.text) ?? 5.0,
                  }),
                );
                if (ctx.mounted) Navigator.pop(ctx, res.statusCode == 200);
              },
              child: const Text('Save Site'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      _changed = true;
      await _loadOverview();
    }
  }

  Future<void> _deleteSite(Map site) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Delete Project Site?', style: TextStyle(color: Colors.redAccent)),
        content: Text(
          'Permanently delete "${site['site_name']}" along with all its sensors, telemetry history, and alert configs?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Site'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/manage/sites/${site['id']}'),
      headers: Map<String, String>.from(await _headers()),
    );
    if (res.statusCode == 200) {
      _changed = true;
      await _loadOverview();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Dialog(
        backgroundColor: const Color(0xFF0B1320),
        insetPadding: const EdgeInsets.all(14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF1E293B)),
        ),
        child: SizedBox(
          width: 680,
          height: 560,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                child: Row(
                  children: [
                    const Icon(Icons.hub, color: Color(0xFF2DD4BF)),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Client & Site Linkage Manager',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, color: Color(0xFF94A3B8)),
                      onPressed: _loadOverview,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF94A3B8)),
                      onPressed: () => Navigator.of(context).pop(_changed),
                    ),
                  ],
                ),
              ),
              TabBar(
                controller: _tabs,
                indicatorColor: const Color(0xFF2DD4BF),
                labelColor: const Color(0xFF2DD4BF),
                unselectedLabelColor: const Color(0xFF94A3B8),
                tabs: [
                  Tab(text: 'Sites & Linkage (${_sites.length})'),
                  Tab(text: 'Client Accounts (${_clients.length})'),
                ],
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF2DD4BF)))
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)))
                        : TabBarView(
                            controller: _tabs,
                            children: [
                              ListView.separated(
                                padding: const EdgeInsets.all(14),
                                itemCount: _sites.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final s = _sites[i] as Map;
                                  final linked = s['account_company'] ?? 'Unassigned';
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF131F33),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFF22334F)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s['site_name']?.toString() ?? 'Site',
                                                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                'Linked Client: $linked • Permit: ${s['mbpj_permit_no'] ?? '-'}',
                                                style: const TextStyle(fontSize: 12, color: Color(0xFF38BDF8)),
                                              ),
                                              Text(
                                                'Limits: Day ${s['db_day_limit']} / Night ${s['db_night_limit']} dBA • Vib ${s['vib_limit_mms']} mm/s',
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Edit & Link Site',
                                          icon: const Icon(Icons.edit, color: Color(0xFF2DD4BF), size: 20),
                                          onPressed: () => _editSite(s),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete Site',
                                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                          onPressed: () => _deleteSite(s),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              ListView.separated(
                                padding: const EdgeInsets.all(14),
                                itemCount: _clients.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final c = _clients[i] as Map;
                                  final active = (c['is_active'] ?? 1) == 1;
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF131F33),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFF22334F)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    c['company_name']?.toString() ?? 'Client',
                                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: active ? const Color(0xFF064E3B) : const Color(0xFF450A0A),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      active ? 'ACTIVE' : 'DISABLED',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        color: active ? const Color(0xFF34D399) : Colors.redAccent,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${c['email']} • Role: ${c['role']}',
                                                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Edit Client',
                                          icon: const Icon(Icons.edit, color: Color(0xFF38BDF8), size: 20),
                                          onPressed: () => _editClient(c),
                                        ),
                                        if (c['role'] != 'admin')
                                          IconButton(
                                            tooltip: 'Delete Client',
                                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                            onPressed: () => _deleteClient(c),
                                          ),
                                      ],
                                    ),
                                  );
                                },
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
}

