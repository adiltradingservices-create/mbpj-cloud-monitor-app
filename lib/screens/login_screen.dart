import '''dart:convert''';
import '''package:flutter/material.dart''';
import '''package:shared_preferences/shared_preferences.dart''';
import '''../core/responsive.dart''';
import '''../services/api_service.dart''';
import '''admin_dashboard.dart''';
import '''client_dashboard.dart''';

class LoginScreen extends StatefulWidget {
const LoginScreen({super.key});

@override
State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
int _tabIndex = 0;

final _emailCtrl = TextEditingController();
final _passCtrl = TextEditingController();
bool _obscurePass = true;
bool _rememberMe = true;
bool _loading = false;
String? _errorMsg;
String? _successMsg;
  final List<Map<String, String>> _savedAccounts = [];

final _regCompanyCtrl = TextEditingController();
final _regPermitCtrl = TextEditingController();
final _regPhoneCtrl = TextEditingController();
final _regEmailCtrl = TextEditingController();
final _regPassCtrl = TextEditingController();
final _regConfirmCtrl = TextEditingController();
bool _obscureRegPass = true;

@override
void initState() {
super.initState();
_loadSavedAccounts();
}

@override
void dispose() {
_emailCtrl.dispose();
_passCtrl.dispose();
_regCompanyCtrl.dispose();
_regPermitCtrl.dispose();
_regPhoneCtrl.dispose();
_regEmailCtrl.dispose();
_regPassCtrl.dispose();
_regConfirmCtrl.dispose();
super.dispose();
}

Future<void> _loadSavedAccounts() async {
final prefs = await SharedPreferences.getInstance();
final lastEmail = prefs.getString('mbpj_last_email') ?? '';
final rawList = prefs.getString('mbpj_saved_accounts');
List<Map<String, String>> parsed = [];
if (rawList != null && rawList.isNotEmpty) {
  try {
    final decoded = jsonDecode(rawList) as List<dynamic>;
    parsed = decoded
        .map((e) => Map<String, String>.from(e as Map))
        .toList();
  } catch (_) {}
}
if (!mounted) return;
setState(() {
  _savedAccounts.clear();
  _savedAccounts.addAll(parsed);
  if (lastEmail.isNotEmpty) _emailCtrl.text = lastEmail;
});
}

Future<void> _persistAccount(String email, String role) async {
final prefs = await SharedPreferences.getInstance();
if (!_rememberMe) {
  await prefs.remove('mbpj_last_email');
  return;
}
await prefs.setString('mbpj_last_email', email);
final updated = _savedAccounts
    .where((a) => (a['email'] ?? '').toLowerCase() != email.toLowerCase())
    .toList();
updated.insert(0, {'email': email, 'role': role});
if (updated.length > 4) updated.removeRange(4, updated.length);
await prefs.setString('mbpj_saved_accounts', jsonEncode(updated));
}
double _passwordStrength(String pass) {
if (pass.isEmpty) return 0;
double score = 0;
if (pass.length >= 6) score += 0.25;
if (pass.length >= 10) score += 0.25;
if (RegExp(r'''[A-Z]''').hasMatch(pass) && RegExp(r'''[a-z]''').hasMatch(pass)) {
  score += 0.25;
}
if (RegExp(r'''[0-9!@#%^*()\-_]''').hasMatch(pass)) score += 0.25;
return score;
}

Future<void> _handleLogin() async {
final email = _emailCtrl.text.trim();
final pass = _passCtrl.text;
if (email.isEmpty || pass.isEmpty) {
  setState(() => _errorMsg = '''Please enter both email and password.''');
  return;
}
setState(() {
  _loading = true;
  _errorMsg = null;
  _successMsg = null;
});
try {
  final res = await ApiService.login(email, pass);
  final role = (res['''user''']?['''role'''] ?? res['''role'''] ?? '''client''').toString();
  await _persistAccount(email, role);
  if (!mounted) return;
  Navigator.pushReplacement(
    context,
    MaterialPageRoute(
      builder: (_) =>
          role == '''admin''' ? const AdminDashboard() : const ClientDashboard(),
    ),
  );
} catch (e) {
  if (!mounted) return;
  setState(() {
    _errorMsg = e.toString().replaceAll('''Exception: ''', '''''');
  });
} finally {
  if (mounted) setState(() => _loading = false);
}
}

Future<void> _handleRegister() async {
final company = _regCompanyCtrl.text.trim();
final email = _regEmailCtrl.text.trim();
final pass = _regPassCtrl.text;
final confirm = _regConfirmCtrl.text;

if (company.isEmpty || email.isEmpty || pass.isEmpty) {
  setState(() => _errorMsg = '''Company name, email, and password are required.''');
  return;
}
if (!email.contains('''@''')) {
  setState(() => _errorMsg = '''Please enter a valid work email address.''');
  return;
}
if (pass.length < 6) {
  setState(() => _errorMsg = '''Password must be at least 6 characters.''');
  return;
}
if (pass != confirm) {
  setState(() => _errorMsg = '''Passwords do not match.''');
  return;
}

setState(() {
  _loading = true;
  _errorMsg = null;
  _successMsg = null;
});

try {
  final res = await ApiService.registerClient(
    companyName: company,
    email: email,
    password: pass,
    phone: _regPhoneCtrl.text.trim(),
    permitNo: _regPermitCtrl.text.trim(),
  );
  if (!mounted) return;
  setState(() {
    _tabIndex = 0;
    _emailCtrl.text = email;
    _passCtrl.clear();
    _successMsg = (res['''message'''] ??
            '''Registration submitted! An administrator will activate your account shortly.''')
        .toString();
  });
} catch (e) {
  if (!mounted) return;
  setState(() {
    _errorMsg = e.toString().replaceAll('''Exception: ''', '''''');
  });
} finally {
  if (mounted) setState(() => _loading = false);
}
}

void _showForgotPasswordDialog() {
final resetCtrl = TextEditingController(text: _emailCtrl.text.trim());
bool sending = false;
showDialog(
  context: context,
  builder: (ctx) => StatefulBuilder(
    builder: (ctx, setDialogState) => AlertDialog(
      backgroundColor: const Color(0xFF161F30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.lock_reset, color: Color(0xFF2DD4BF)),
          SizedBox(width: 10),
          Text('''Account Recovery''',
              style: TextStyle(color: Colors.white, fontSize: 17)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '''Enter your registered contractor or operator email to notify the system administrator for a password reset.''',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: resetCtrl,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: _inputDeco('''Registered Email''', Icons.email_outlined),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: sending ? null : () => Navigator.pop(ctx),
          child: const Text('''Cancel''', style: TextStyle(color: Color(0xFF94A3B8))),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
          ),
          onPressed: sending
              ? null
              : () async {
                  final em = resetCtrl.text.trim();
                  if (em.isEmpty) return;
                  setDialogState(() => sending = true);
                  try {
                    final res = await ApiService.requestPasswordReset(em);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      setState(() {
                        _errorMsg = null;
                        _successMsg = (res['''message'''] ??
                                '''Password reset notice sent to administrator.''')
                            .toString();
                      });
                    }
                  } catch (e) {
                    setDialogState(() => sending = false);
                  }
                },
          child: Text(sending ? '''Sending...''' : '''Request Reset'''),
        ),
      ],
    ),
  ),
);
}

InputDecoration _inputDeco(String label, IconData icon, {Widget? suffix}) {
return InputDecoration(
  labelText: label,
  labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
  prefixIcon: Icon(icon, color: const Color(0xFF2DD4BF), size: 20),
  suffixIcon: suffix,
  filled: true,
  fillColor: const Color(0xFF0B1220),
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFF1E293B)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFF2DD4BF), width: 1.5),
  ),
);
}

@override
Widget build(BuildContext context) {
final isWide = !Responsive.isMobile(context) && MediaQuery.of(context).size.width >= 820;

return Scaffold(
  backgroundColor: const Color(0xFF080E1A),
  body: Container(
    decoration: const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(-0.4, -0.6),
        radius: 1.3,
        colors: [
          Color(0xFF102A3A),
          Color(0xFF080E1A),
        ],
      ),
    ),
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isWide ? 880 : 440),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF111827).withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFF2DD4BF).withValues(alpha: 0.25),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 32,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 5, child: _buildBrandPanel()),
                        Expanded(flex: 6, child: _buildAuthFormPanel()),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildMobileHeader(),
                        _buildAuthFormPanel(),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  ),
);
}

Widget _buildBrandPanel() {
return Container(
  padding: const EdgeInsets.all(32),
  decoration: const BoxDecoration(
    borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0F2937), Color(0xFF0B1324)],
    ),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0D9488).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF2DD4BF).withValues(alpha: 0.45),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                '''assets/images/app_logo.png''',
                width: 54,
                height: 54,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            '''MBPJ Cloud Monitor''',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '''Real-Time Acoustic (dBA) plus Structural Vibration (mm/s) Compliance Telemetry Portal.''',
            style: TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
        ],
      ),
      const SizedBox(height: 28),
      Column(
        children: [
          _featureRow(Icons.sensors, '''24/7 Live Moxa TCP Telemetry Stream'''),
          const SizedBox(height: 12),
          _featureRow(Icons.verified_user_outlined, '''MBPJ Day and Night Threshold Compliance'''),
          const SizedBox(height: 12),
          _featureRow(Icons.picture_as_pdf_outlined, '''Automated Audit Reports and Instant Alerts'''),
        ],
      ),
    ],
  ),
);
}

Widget _featureRow(IconData icon, String text) {
return Row(
  children: [
    Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: const Color(0xFF2DD4BF).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: const Color(0xFF2DD4BF), size: 16),
    ),
    const SizedBox(width: 10),
    Expanded(
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
      ),
    ),
  ],
);
}

Widget _buildMobileHeader() {
return Padding(
  padding: const EdgeInsets.fromLTRB(24, 26, 24, 6),
  child: Column(
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF0D9488).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF2DD4BF).withValues(alpha: 0.45),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            '''assets/images/app_logo.png''',
            width: 56,
            height: 56,
            fit: BoxFit.cover,
          ),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        '''MBPJ Cloud Monitor''',
        style: TextStyle(
          color: Colors.white,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        '''Acoustic and Vibration Compliance Portal''',
        style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
      ),
    ],
  ),
);
}

Widget _buildAuthFormPanel() {
final strength = _passwordStrength(_regPassCtrl.text);
final strengthColor = strength <= 0.25
    ? const Color(0xFFF87171)
    : strength <= 0.5
        ? const Color(0xFFFBBF24)
        : const Color(0xFF34D399);
final strengthLabel = strength == 0
    ? ''''''
    : strength <= 0.25
        ? '''Weak'''
        : strength <= 0.5
            ? '''Fair'''
            : '''Strong''';

return Padding(
  padding: const EdgeInsets.all(24),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1220),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1E293B)),
        ),
        child: Row(
          children: [
            Expanded(child: _tabButton('''Sign In''', 0)),
            Expanded(child: _tabButton('''Create Account''', 1)),
          ],
        ),
      ),
      const SizedBox(height: 18),

      if (_errorMsg != null) ...[
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: const Color(0xFF7F1D1D).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFF87171)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: Color(0xFFF87171), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_errorMsg!,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      if (_successMsg != null) ...[
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: const Color(0xFF064E3B).withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF34D399)),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline,
                  color: Color(0xFF34D399), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_successMsg!,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      if (_tabIndex == 0) ...[
        if (_savedAccounts.isNotEmpty) ...[
          const Text(
            '''Saved Profiles''',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _savedAccounts.map((acc) {
              final em = acc['''email'''] ?? '''''';
              final rl = (acc['''role'''] ?? '''client''').toUpperCase();
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _emailCtrl.text = em),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161F30),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2DD4BF).withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        rl == '''ADMIN''' ? Icons.admin_panel_settings : Icons.person,
                        size: 13,
                        color: const Color(0xFF2DD4BF),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        em,
                        style: const TextStyle(color: Colors.white, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
        ],

        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco('''Email Address''', Icons.email_outlined),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passCtrl,
          obscureText: _obscurePass,
          onSubmitted: (_) => _loading ? null : _handleLogin(),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco(
            '''Password''',
            Icons.lock_outline,
            suffix: IconButton(
              icon: Icon(
                _obscurePass ? Icons.visibility_off : Icons.visibility,
                color: const Color(0xFF94A3B8),
                size: 20,
              ),
              onPressed: () => setState(() => _obscurePass = !_obscurePass),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: _rememberMe,
                    activeColor: const Color(0xFF0D9488),
                    onChanged: (v) => setState(() => _rememberMe = v ?? true),
                  ),
                ),
                const SizedBox(width: 6),
                const Text('''Remember account''',
                    style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5)),
              ],
            ),
            TextButton(
              onPressed: _showForgotPasswordDialog,
              child: const Text(
                '''Forgot Password?''',
                style: TextStyle(color: Color(0xFF2DD4BF), fontSize: 12.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loading ? null : _handleLogin,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.login_rounded, size: 20),
            label: Text(
              _loading ? '''Authenticating...''' : '''Sign In to Portal''',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ] else ...[
        TextField(
          controller: _regCompanyCtrl,
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco('''Company / Contractor Name *''', Icons.business),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _regPermitCtrl,
                textInputAction: TextInputAction.next,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDeco('''MBPJ Permit (Opt)''', Icons.badge_outlined),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _regPhoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDeco('''WhatsApp / Phone''', Icons.phone_outlined),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco('''Work Email *''', Icons.email_outlined),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPassCtrl,
          obscureText: _obscureRegPass,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco(
            '''Password (min 6 chars) *''',
            Icons.lock_outline,
            suffix: IconButton(
              icon: Icon(
                _obscureRegPass ? Icons.visibility_off : Icons.visibility,
                color: const Color(0xFF94A3B8),
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscureRegPass = !_obscureRegPass),
            ),
          ),
        ),
        if (strengthLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: strength,
                    minHeight: 5,
                    backgroundColor: const Color(0xFF1E293B),
                    valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                strengthLabel,
                style: TextStyle(
                    color: strengthColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _regConfirmCtrl,
          obscureText: _obscureRegPass,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _inputDeco('''Confirm Password *''', Icons.check_circle_outline),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loading ? null : _handleRegister,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.person_add_alt_1, size: 20),
            label: Text(
              _loading ? '''Submitting...''' : '''Request Contractor Access''',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],

      const SizedBox(height: 16),
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_done_outlined,
              size: 14, color: Color(0xFF34D399)),
          SizedBox(width: 6),
          Text(
            '''Encrypted TLS Telemetry | Asia/Kuala_Lumpur (UTC+8)''',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
          ),
        ],
      ),
    ],
  ),
);
}

Widget _tabButton(String label, int index) {
final active = _tabIndex == index;
return GestureDetector(
  onTap: () => setState(() {
    _tabIndex = index;
    _errorMsg = null;
    _successMsg = null;
  }),
  child: AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: active ? const Color(0xFF0D9488) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Center(
      child: Text(
        label,
        style: TextStyle(
          color: active ? Colors.white : const Color(0xFF94A3B8),
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          fontSize: 13.5,
        ),
      ),
    ),
  ),
);
}
}
