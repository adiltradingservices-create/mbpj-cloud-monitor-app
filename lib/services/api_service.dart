import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_config.dart';

class ApiService {
  static Future<dynamic> login(String email, String password) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Login failed');

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', data['token']);
    await prefs.setString('user', jsonEncode(data['user']));
    return data;
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }

  static Future<dynamic> getSavedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString('user');
    return str != null ? jsonDecode(str) : null;
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  static Future<dynamic> _authHeaders() async {
    final token = await getToken();
    return <String, String>{
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static Future<List<dynamic>> getSites() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/client/sites'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to load sites');
    return jsonDecode(res.body) as List<dynamic>;
  }

  static Future<dynamic> getAdminOverview() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/admin/overview'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to load admin overview');
    return jsonDecode(res.body);
  }

  static Future<void> createClient(String company, String email, String password) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/clients'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode({'company_name': company, 'email': email, 'password': password}),
    );
    if (res.statusCode != 200) throw Exception(jsonDecode(res.body)['error'] ?? 'Failed to create client');
  }

  static Future<void> createSite({
    int clientId = 1,
    required String siteName,
    required String clientName,
    String contractorName = '',
    String permitNo = '',
    String locationAddress = '',
    double dbDayLimit = 75.0,
    double dbNightLimit = 65.0,
    double vibLimit = 5.0,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/sites'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode({
        'client_id': clientId,
        'site_name': siteName,
        'client_name': clientName,
        'contractor_name': contractorName,
        'mbpj_permit_no': permitNo,
        'location_address': locationAddress,
        'db_day_limit': dbDayLimit,
        'db_night_limit': dbNightLimit,
        'vib_limit_mms': vibLimit,
      }),
    );
    if (res.statusCode != 200) throw Exception(jsonDecode(res.body)['error'] ?? 'Failed to create site');
  }

  static Future<void> createDevice({
    required int siteId,
    required String type,
    required String label,
    required String deviceIp,
    required int port,
    int channelNo = 1,
    String nvrUser = 'admin',
    String nvrPass = '',
    String? streamPath,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/devices'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode({
        'site_id': siteId,
        'device_type': type,
        'device_label': label,
        'device_ip': deviceIp,
        'moxa_tcp_port': port,
        'channel_no': channelNo,
        'nvr_user': nvrUser,
        'nvr_pass': nvrPass,
        'stream_path': streamPath,
      }),
    );
    if (res.statusCode != 200) throw Exception(jsonDecode(res.body)['error'] ?? 'Failed to add device');
  }

  static Future<List<dynamic>> getTelemetryHistory(int deviceId) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/client/telemetry/$deviceId?limit=40'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) return [];
    return jsonDecode(res.body) as List<dynamic>;
  }

  static Future<List<dynamic>> getRecordings(String streamPath) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/client/recordings/$streamPath'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) return [];
    return jsonDecode(res.body) as List<dynamic>;
  }

  static Future<dynamic> getSiteReport(int siteId, {int hours = 24, String? date, String type = 'all'}) async {
    final query = date != null ? 'date=$date&type=$type' : 'hours=$hours&type=$type';
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/reports/site/$siteId?$query'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to load compliance report (${res.statusCode})');
    return jsonDecode(res.body);
  }

  static Future<Uint8List> downloadSiteExcel(
    int siteId, {
    required String date,
    String type = 'all',
  }) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/reports/site/$siteId/excel?date=$date&type=$type'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to generate Excel workbook (${res.statusCode})');
    return res.bodyBytes;
  }

  static Future<Map<String, dynamic>> getSiteRangeReport(
    int siteId, {
    required String startDate,
    required String endDate,
    String type = 'all',
  }) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/reports/site/$siteId/range?start_date=$startDate&end_date=$endDate&type=$type'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to load multi-day report (${res.statusCode})');
    return Map<String, dynamic>.from(jsonDecode(res.body));
  }

  static Future<Uint8List> downloadSiteRangeExcel(
    int siteId, {
    required String startDate,
    required String endDate,
    String type = 'all',
  }) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/reports/site/$siteId/range/excel?start_date=$startDate&end_date=$endDate&type=$type'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to generate multi-day Excel (${res.statusCode})');
    return res.bodyBytes;
  }

  static Future<Map<String, dynamic>> updateDeviceCalibration(
    int deviceId, {
    String? serialNumber,
    String? calibrationCertNo,
    String? calibrationExpiry,
  }) async {
    final headers = await _authHeaders();
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices/$deviceId/calibration'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'serial_number': serialNumber ?? '',
        'calibration_cert_no': calibrationCertNo ?? '',
        'calibration_expiry': calibrationExpiry ?? '',
      }),
    );
    final decoded = jsonDecode(res.body);
    if (res.statusCode != 200) {
      throw Exception(decoded['error'] ?? 'Calibration update failed (${res.statusCode})');
    }
    return Map<String, dynamic>.from(decoded);
  }

  static Future<String> createMagicLink(int siteId, {int hours = 168, String label = 'MBPJ Officer / Client Viewer'}) async {
    final headers = await _authHeaders();
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/portal/generate'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'site_id': siteId,
        'hours': hours,
        'label': label,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Failed (${res.statusCode}): ${res.body}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['url']?.toString() ?? '';
  }

  static Future<dynamic> getManageDevices() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to load devices (${res.statusCode})');
    return jsonDecode(res.body);
  }

  static Future<void> linkManageDevice({
    int? siteId,
    String? newSiteName,
    required String deviceLabel,
    required String deviceType,
    int? moxaTcpPort,
    String? rtspUrl,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode({
        'site_id': siteId,
        'new_site_name': newSiteName,
        'device_label': deviceLabel,
        'device_type': deviceType,
        'moxa_tcp_port': moxaTcpPort,
        'rtsp_url': rtspUrl,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to link device');
  }

  static Future<void> updateManageDevice(
    int deviceId, {
    int? siteId,
    String? deviceLabel,
    String? deviceType,
    int? moxaTcpPort,
    String? rtspUrl,
  }) async {
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices/$deviceId'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode({
        'site_id': siteId,
        'device_label': deviceLabel,
        'device_type': deviceType,
        'moxa_tcp_port': moxaTcpPort,
        'rtsp_url': rtspUrl,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to update device');
  }

  static Future<void> deleteManageDevice(int deviceId) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices/$deviceId'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to unlink device');
  }

  static Future<dynamic> troubleshootDevice(int deviceId) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices/$deviceId/troubleshoot'),
      headers: Map<String, String>.from(await _authHeaders()),
    );
    if (res.statusCode != 200) throw Exception('Failed to run diagnostics');
    return jsonDecode(res.body);
  }

  static Future<dynamic> injectTestPacket(int deviceId, {double? value}) async {
    final bodyMap = <String, dynamic>{};
    if (value != null) bodyMap['value'] = value;
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/manage/devices/$deviceId/test-packet'),
      headers: Map<String, String>.from(await _authHeaders()),
      body: jsonEncode(bodyMap),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to inject test packet');
    return data;
  }

  static Future<dynamic> registerClient({
    required String companyName,
    required String email,
    required String password,
    String? phone,
    String? permitNo,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'company_name': companyName,
        'email': email,
        'password': password,
        'phone': phone,
        'permit_no': permitNo,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Registration failed');
    return data;
  }

  static Future<dynamic> requestPasswordReset(String email) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Reset request failed');
    return data;
  }
}
