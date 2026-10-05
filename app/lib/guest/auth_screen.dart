import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import '../core/providers.dart';

// Auth (§7.1): phone + OTP (primary), email/password, signup with NDPA consent.
// On success the session token is stored and the API client is authorized.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override ConsumerState<AuthScreen> createState() => _AuthState();
}

class _AuthState extends ConsumerState<AuthScreen> {
  final phoneCtl = TextEditingController();
  final otpCtl = TextEditingController();
  final emailCtl = TextEditingController();
  final passCtl = TextEditingController();
  final nameCtl = TextEditingController();
  bool ndpa = false;
  bool otpSent = false;
  bool forgotSent = false;
  String err = '';

  void _authed(String token) {
    ref.read(apiProvider).token = token;
    ref.read(sessionProvider.notifier).state = token;
  }

  // Canonical phone form (mirrors backend normPhone): request and verify must
  // send the SAME string even if the user re-types +234… vs 080… between taps.
  static String _normPhone(String raw) {
    var s = raw.replaceAll(RegExp(r'[\s\-.()]'), '');
    if (s.startsWith('+234')) { s = '0${s.substring(4)}'; } else if (s.startsWith('234') && s.length > 10) { s = '0${s.substring(3)}'; }
    return s;
  }

  Future<void> _requestOtp() async {
    try {
      final api = ref.read(apiProvider);
      final phone = _normPhone(phoneCtl.text);
      await api.post('/auth/signup', {'phone_number': phone, 'full_name': nameCtl.text.isEmpty ? 'Guest' : nameCtl.text, 'ndpa_consent': ndpa});
      await api.post('/auth/otp/request', {'phone_number': phone});
      setState(() { otpSent = true; err = ''; });
    } catch (e) { setState(() => err = '$e'); }
  }

  Future<void> _verifyOtp() async {
    try {
      final r = await ref.read(apiProvider).post('/auth/otp/verify', {'phone_number': _normPhone(phoneCtl.text), 'code': otpCtl.text.trim()});
      _authed(r['access_token']);
    } catch (e) { setState(() => err = '$e'); }
  }

  Future<void> _emailLogin() async {
    try {
      final r = await ref.read(apiProvider).post('/auth/login', {'email': emailCtl.text, 'password': passCtl.text});
      _authed(r['access_token']);
    } catch (e) { setState(() => err = '$e'); }
  }

  // Forgot password over the phone-OTP channel (no email dependency in v1):
  // Send code reuses the phone field above, then code + new password confirms.
  Future<void> _forgotRequest() async {
    try {
      await ref.read(apiProvider).post('/auth/password-reset/request', {'phone_number': _normPhone(phoneCtl.text)});
      setState(() { forgotSent = true; err = ''; });
    } catch (e) { setState(() => err = '$e'); }
  }

  Future<void> _forgotConfirm() async {
    try {
      await ref.read(apiProvider).post('/auth/password-reset/confirm',
          {'phone_number': _normPhone(phoneCtl.text), 'code': otpCtl.text.trim(), 'new_password': passCtl.text});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset — log in with the new password.')));
      setState(() => forgotSent = false);
    } catch (e) { setState(() => err = '$e'); }
  }

  // Apple sign-in. Authored-UNVERIFIED until `flutter pub get` +
  // Services ID exists; server verifies the identityToken (aud gate).
  Future<void> _apple() async {
    try {
      final cred = await SignInWithApple.getAppleIDCredential(scopes: [AppleIDAuthorizationScopes.email]);
      final r = await ref.read(apiProvider).post('/auth/apple', {'identity_token': cred.identityToken});
      _authed(r['access_token']);
    } catch (e) { setState(() => err = '$e'); }
  }
  Future<void> _google() async {
    try {
      final accounts = GoogleSignIn(scopes: ['email']);
      final acct = await accounts.signIn();
      if (acct == null) return;
      final auth = await acct.authentication;
      final r = await ref.read(apiProvider).post('/auth/google', {'id_token': auth.idToken});
      _authed(r['access_token']);
    } catch (e) { setState(() => err = '$e'); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Welcome', style: ShortlefyType.headline(context, size: 20))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Text('Your premium Nigerian stays start here.', style: ShortlefyType.headline(context, size: 24)),
        const SizedBox(height: 14),
        if (err.isNotEmpty)
          Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: ShortlefyColors.alertTerracotta.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
            child: Text(err, style: const TextStyle(color: ShortlefyColors.alertTerracotta, fontSize: 13))),
        const SectionHeader(title: 'Phone + OTP'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            TextField(controller: nameCtl, decoration: const InputDecoration(hintText: 'Full name')),
            TextField(controller: phoneCtl, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: '+234 ...')),
            CheckboxListTile(value: ndpa, contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => ndpa = v ?? false), title: const Text('I consent to ID-document storage (NDPA)', style: TextStyle(fontSize: 13))),
            ShortlefyButton(label: 'Send code', onPressed: _requestOtp),
            if (otpSent) Row(children: [Expanded(child: TextField(controller: otpCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: '6-digit code'))), IconButton(icon: const Icon(Icons.arrow_forward, color: ShortlefyColors.navy), onPressed: _verifyOtp)]),
          ])),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Email'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            TextField(controller: emailCtl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'Email')),
            TextField(controller: passCtl, obscureText: true, decoration: const InputDecoration(hintText: 'Password')),
            const SizedBox(height: 8),
            ShortlefyButton(label: 'Log in', onPressed: _emailLogin, primary: false),
            const SizedBox(height: 4),
            // Forgot password: code goes to the PHONE number above, confirm
            // with code + the new password typed in the Email password field.
            TextButton(onPressed: _forgotRequest, child: const Text('Forgot password? Send reset code to my phone')),
            if (forgotSent) Row(children: [Expanded(child: TextField(controller: otpCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Reset code'))), IconButton(icon: const Icon(Icons.arrow_forward, color: ShortlefyColors.navy), onPressed: _forgotConfirm)]),
          ])),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Social'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            const Text('Needs platform OAuth config — see BUILD_LOG.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 8),
            ShortlefyButton(label: 'Continue with Google', onPressed: _google, primary: false),
            const SizedBox(height: 8),
            ShortlefyButton(label: 'Continue with Apple', onPressed: _apple, primary: false),
          ])),
      ]),
    );
  }
}
