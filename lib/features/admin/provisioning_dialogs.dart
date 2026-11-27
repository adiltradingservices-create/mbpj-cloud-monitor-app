import 'package:flutter/material.dart';
import '../../services/api_service.dart';

/// 1. Admin Dialog: Create Client Login Account
Future<bool?> showCreateClientDialog(BuildContext context) {
  final formKey = GlobalKey<FormState>();
  final companyCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool isSaving = false;

  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: const Color(0xFF161F30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF2DD4BF)),
            SizedBox(width: 10),
            Text('Add Client Portal Account', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _input(companyCtrl, 'Client / Company Name *', Icons.business, hint: 'e.g. Sunway Construction Sdn Bhd', required: true),
                const SizedBox(height: 12),
                _input(emailCtrl, 'Client Login Email *', Icons.email_outlined, hint: 'client@sunway.com.my', required: true),
                const SizedBox(height: 12),
                _input(passCtrl, 'Initial Password *', Icons.lock_outline, obscure: true, required: true),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: isSaving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
            icon: const Icon(Icons.check, size: 18),
            label: Text(isSaving ? 'Saving...' : 'Create Client'),
            onPressed: isSaving
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setState(() => isSaving = true);
                    try {
                      await ApiService.createClient(companyCtrl.text.trim(), emailCtrl.text.trim(), passCtrl.text);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setState(() => isSaving = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.redAccent));
                      }
                    }
                  },
          ),
        ],
      ),
    ),
  );
}

/// 2. Admin Dialog: Create New Construction Site with Client & MBPJ Permit Details
Future<bool?> showAddSiteDialog(BuildContext context, {List<dynamic> clients = const [], int? defaultClientId}) {
  final formKey = GlobalKey<FormState>();
  int selectedClientId = defaultClientId ?? (clients.isNotEmpty ? clients.first['id'] : 1);
  final clientNameCtrl = TextEditingController(
    text: clients.isNotEmpty ? (clients.first['company_name'] ?? '') : '',
  );
  final siteNameCtrl = TextEditingController();
  final contractorCtrl = TextEditingController();
  final permitCtrl = TextEditingController(text: 'MBPJ/ENG/2026/');
  final addressCtrl = TextEditingController();
  final dayLimitCtrl = TextEditingController(text: '75.0');
  final nightLimitCtrl = TextEditingController(text: '65.0');
  final vibLimitCtrl = TextEditingController(text: '5.0');
  bool isSaving = false;

  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: const Color(0xFF161F30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.add_business_rounded, color: Color(0xFF2DD4BF)),
            SizedBox(width: 10),
            Text('Add New Construction Site', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 530,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (clients.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                      value: clients.any((c) => c['id'] == selectedClientId) ? selectedClientId : clients.first['id'],
                      dropdownColor: const Color(0xFF0F172A),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Assigned Client Portal Account',
                        labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        prefixIcon: const Icon(Icons.account_circle_outlined, size: 18, color: Color(0xFF64748B)),
                        filled: true,
                        fillColor: const Color(0xFF0F172A),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: clients
                          .map((c) => DropdownMenuItem<int>(
                                value: c['id'],
                                child: Text('${c['company_name']} (${c['email']})'),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          final match = clients.firstWhere((c) => c['id'] == val);
                          setState(() {
                            selectedClientId = val;
                            clientNameCtrl.text = match['company_name'] ?? '';
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  _input(clientNameCtrl, 'Client / Developer Name *', Icons.business,
                      hint: 'e.g. Sunway Property Sdn Bhd', required: true),
                  const SizedBox(height: 12),
                  _input(siteNameCtrl, 'Site / Project Name *', Icons.location_city,
                      hint: 'e.g. PJ Section 13 Piling Site B', required: true),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _input(contractorCtrl, 'Main Contractor', Icons.engineering, hint: 'e.g. Bina Puri')),
                      const SizedBox(width: 12),
                      Expanded(child: _input(permitCtrl, 'MBPJ Permit No.', Icons.verified_user, hint: 'MBPJ/ENG/2026/104')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _input(addressCtrl, 'Site Address / Lot No.', Icons.pin_drop,
                      hint: 'Jalan Kemajuan, Seksyen 13, 46200 Petaling Jaya'),
                  const SizedBox(height: 16),
                  const Text('MBPJ COMPLIANCE THRESHOLDS',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _input(dayLimitCtrl, 'Day Limit (dBA)', Icons.wb_sunny, isNumber: true)),
                      const SizedBox(width: 10),
                      Expanded(child: _input(nightLimitCtrl, 'Night Limit (dBA)', Icons.nights_stay, isNumber: true)),
                      const SizedBox(width: 10),
                      Expanded(child: _input(vibLimitCtrl, 'Vibration (mm/s)', Icons.vibration, isNumber: true)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: isSaving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: Text(isSaving ? 'Creating...' : 'Create Site'),
            onPressed: isSaving
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setState(() => isSaving = true);
                    try {
                      await ApiService.createSite(
                        clientId: selectedClientId,
                        siteName: siteNameCtrl.text.trim(),
                        clientName: clientNameCtrl.text.trim(),
                        contractorName: contractorCtrl.text.trim(),
                        permitNo: permitCtrl.text.trim(),
                        locationAddress: addressCtrl.text.trim(),
                        dbDayLimit: double.tryParse(dayLimitCtrl.text) ?? 75.0,
                        dbNightLimit: double.tryParse(nightLimitCtrl.text) ?? 65.0,
                        vibLimit: double.tryParse(vibLimitCtrl.text) ?? 5.0,
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setState(() => isSaving = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.redAccent));
                      }
                    }
                  },
          ),
        ],
      ),
    ),
  );
}

/// 3. Admin Dialog: Add Hardware Device via IP Address & Port No.
Future<bool?> showAddDeviceDialog(BuildContext context, {required int siteId, required String siteName}) {
  final formKey = GlobalKey<FormState>();
  String deviceType = 'sound_meter';
  final labelCtrl = TextEditingController();
  final ipCtrl = TextEditingController();
  final portCtrl = TextEditingController(text: '5001');
  final channelCtrl = TextEditingController(text: '1');
  final nvrUserCtrl = TextEditingController(text: 'admin');
  final nvrPassCtrl = TextEditingController();
  bool isSaving = false;

  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: const Color(0xFF161F30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.router_rounded, color: Color(0xFF38BDF8)),
                SizedBox(width: 10),
                Text('Add Device (IP Address & Port)', style: TextStyle(color: Colors.white, fontSize: 18)),
              ],
            ),
            const SizedBox(height: 4),
            Text('Target Site: $siteName', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          ],
        ),
        content: SizedBox(
          width: 490,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'sound_meter', label: Text('Sound Meter'), icon: Icon(Icons.graphic_eq, size: 16)),
                      ButtonSegment(value: 'vibration_meter', label: Text('Vibration'), icon: Icon(Icons.vibration, size: 16)),
                      ButtonSegment(value: 'cctv_camera', label: Text('Dahua NVR'), icon: Icon(Icons.videocam, size: 16)),
                    ],
                    selected: {deviceType},
                    onSelectionChanged: (sel) {
                      setState(() {
                        deviceType = sel.first;
                        if (deviceType == 'sound_meter') portCtrl.text = '5001';
                        if (deviceType == 'vibration_meter') portCtrl.text = '5002';
                        if (deviceType == 'cctv_camera') portCtrl.text = '554';
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  _input(
                    labelCtrl,
                    'Device Label / Location *',
                    Icons.label_outline,
                    hint: deviceType == 'cctv_camera' ? 'e.g. Main Gate Overview Cam 01' : 'e.g. Boundary Sound Meter 01',
                    required: true,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _input(
                          ipCtrl,
                          deviceType == 'cctv_camera' ? 'Dahua NVR IP / VPN IP *' : 'Moxa / Site IP Address *',
                          Icons.lan,
                          hint: deviceType == 'cctv_camera' ? '10.8.0.2 or 192.168.1.108' : '217.15.162.79',
                          required: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _input(
                          portCtrl,
                          deviceType == 'cctv_camera' ? 'RTSP Port *' : 'TCP Port *',
                          Icons.numbers,
                          isNumber: true,
                          required: true,
                        ),
                      ),
                    ],
                  ),
                  if (deviceType == 'cctv_camera') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _input(channelCtrl, 'NVR Channel #', Icons.grid_view, isNumber: true)),
                        const SizedBox(width: 10),
                        Expanded(child: _input(nvrUserCtrl, 'NVR User', Icons.person_outline)),
                        const SizedBox(width: 10),
                        Expanded(child: _input(nvrPassCtrl, 'NVR Password', Icons.lock_outline, obscure: true)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Text(
                      deviceType == 'cctv_camera'
                          ? 'Auto-connects Dahua NVR RTSP sub-stream and starts 30-day cloud recording.'
                          : 'Opens TCP port ${portCtrl.text} on VPS for Moxa NPort 5110 TCP Client push.',
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: isSaving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
            icon: const Icon(Icons.add_link, size: 18),
            label: Text(isSaving ? 'Activating...' : 'Save & Activate'),
            onPressed: isSaving
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setState(() => isSaving = true);
                    try {
                      await ApiService.createDevice(
                        siteId: siteId,
                        type: deviceType,
                        label: labelCtrl.text.trim(),
                        deviceIp: ipCtrl.text.trim(),
                        port: int.tryParse(portCtrl.text.trim()) ?? 5001,
                        channelNo: int.tryParse(channelCtrl.text.trim()) ?? 1,
                        nvrUser: nvrUserCtrl.text.trim(),
                        nvrPass: nvrPassCtrl.text,
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setState(() => isSaving = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.redAccent));
                      }
                    }
                  },
          ),
        ],
      ),
    ),
  );
}

Widget _input(
  TextEditingController ctrl,
  String label,
  IconData icon, {
  String? hint,
  bool required = false,
  bool isNumber = false,
  bool obscure = false,
}) {
  return TextFormField(
    controller: ctrl,
    obscureText: obscure,
    keyboardType: isNumber ? TextInputType.number : TextInputType.text,
    style: const TextStyle(color: Colors.white, fontSize: 13),
    validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
      hintStyle: const TextStyle(color: Color(0xFF475569), fontSize: 12),
      prefixIcon: Icon(icon, size: 18, color: const Color(0xFF64748B)),
      filled: true,
      fillColor: const Color(0xFF0F172A),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2DD4BF))),
    ),
  );
}
