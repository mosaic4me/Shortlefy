import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'auth_screen.dart';

// Profile: NIN/BVN verification (required pre-first-payment), role switcher,
// display-currency preference (cosmetic; charges always NGN).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override ConsumerState<ProfileScreen> createState() => _PState();
}
class _PState extends ConsumerState<ProfileScreen> {
  final kycCtl = TextEditingController();
  final pwCur = TextEditingController();
  final pwNew = TextEditingController();
  String kycType = 'nin';
  String kycMsg = '';
  String currency = 'NGN';
  String language = 'en';
  String displayName = '';
  String contactLine = '';
  String? photoUrl;
  List<dynamic> notifications = [];
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
        try {
        final me = await api.get('/account/me');
        notifications = await api.get('/notifications/mine') as List? ?? [];
        if (mounted) {
          setState(() {
          currency = me['display_currency'] ?? 'NGN';
          language = me['display_language'] ?? 'en';
          displayName = '${me['full_name'] ?? ''}';
          final photo = '${me['profile_photo_url'] ?? ''}';
          photoUrl = photo.isNotEmpty ? photo : null;
          final phone = '${me['phone_number'] ?? ''}';
          final email = '${me['email'] ?? ''}';
          contactLine = phone.isNotEmpty ? phone : email;
          });
        }
      } catch (_) {}
    });
  }
  Future<void> _pickAvatar() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024);
      if (f == null) return;
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final uri = Uri.parse('${api.baseUrl}/account/avatar');
      final req = http.MultipartRequest('POST', uri)..headers['Authorization'] = 'Bearer ${ref.read(sessionProvider)}';
      req.files.add(await http.MultipartFile.fromPath('file', f.path));
      final res = await req.send();
      if (!mounted) return;
      if (res.statusCode < 300) {
        final me = await api.get('/account/me');
        if (!mounted) return;
        setState(() => photoUrl = '${me['profile_photo_url'] ?? ''}');
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload failed (${res.statusCode}).')));
      }
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _editName() async {
    final ctl = TextEditingController(text: displayName);
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Display name'),
      content: TextField(controller: ctl, decoration: const InputDecoration(hintText: 'Full name')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
    ));
    if (ok != true) return;
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final r = await api.patch('/account/profile', {'full_name': ctl.text.trim()});
      if (mounted) setState(() => displayName = '${r['full_name'] ?? ctl.text}');
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _verify() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final r = await api.post('/identity/verify', {'type': kycType, 'value': kycCtl.text});
      setState(() => kycMsg = (r['verified'] == true) ? 'Verified ✓' : 'Pending review (or stub key — see BUILD_LOG).');
    } catch (e) { setState(() => kycMsg = e.toString()); }
  }
  @override
  Widget build(BuildContext context, ) {
    // Logged out → auth screens (browsing elsewhere stays open per §7.1).
    if (ref.watch(sessionProvider) == null) return const AuthScreen();
    final role = ref.watch(roleProvider);
    return Scaffold(
      appBar: AppBar(title: Text('Profile', style: ShortlefyType.headline(context, size: 20))),
      backgroundColor: ShortlefyColors.canvas,
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
        // Identity header: photo (or initial) + name + contact from /account/me.
        // Tap the avatar to upload, pencil to rename.
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            GestureDetector(
              onTap: _pickAvatar,
              child: Stack(children: [
                Container(width: 64, height: 64,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.maroon),
                  alignment: Alignment.center,
                  clipBehavior: Clip.antiAlias,
                  child: (photoUrl != null && photoUrl!.isNotEmpty)
                      ? Image.network(photoUrl!, width: 64, height: 64, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Text(displayName.isNotEmpty ? displayName.substring(0, 1).toUpperCase() : 'S',
                              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)))
                      : Text(displayName.isNotEmpty ? displayName.substring(0, 1).toUpperCase() : 'S',
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
                Positioned(right: 0, bottom: 0, child: Container(width: 22, height: 22,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy),
                  child: const Icon(Icons.camera_alt, size: 12, color: Colors.white))),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(displayName.isNotEmpty ? displayName : 'Shortlefy guest',
                    style: ShortlefyType.headline(context, size: 18))),
                IconButton(icon: const Icon(Icons.edit, size: 16, color: Colors.grey), onPressed: _editName),
              ]),
              if (contactLine.isNotEmpty)
                Text(contactLine, style: const TextStyle(fontSize: 13, color: Colors.grey)),
            ])),
            const VerifiedBadge(),
          ])),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Identity'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('NIN/BVN verification — required before first payment.', style: TextStyle(fontSize: 13, color: Colors.grey)),
            Row(children: [
              DropdownButton<String>(value: kycType, items: const [DropdownMenuItem(value: 'nin', child: Text('NIN')), DropdownMenuItem(value: 'bvn', child: Text('BVN'))], onChanged: (v) => setState(() => kycType = v!)),
              Expanded(child: TextField(controller: kycCtl, decoration: const InputDecoration(hintText: 'ID number'))),
              IconButton(icon: const Icon(Icons.verified_user, color: ShortlefyColors.navy), onPressed: _verify),
            ]),
            if (kycMsg.isNotEmpty) Text(kycMsg, style: const TextStyle(color: ShortlefyColors.maroon)),
          ])),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Account'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Role — one account, guest + owner profiles.', style: TextStyle(fontSize: 13, color: Colors.grey)),
        DropdownButton<AppRole>(value: role, items: const [DropdownMenuItem(value: AppRole.guest, child: Text('Guest')), DropdownMenuItem(value: AppRole.owner, child: Text('Owner')), DropdownMenuItem(value: AppRole.admin, child: Text('Admin'))], onChanged: (v) async {
          if (v == null) return;
          // Owner mode requires a server-approved owner profile (never self-granted).
          if (v == AppRole.owner) {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            try {
              final r = Map<String, dynamic>.from(await api.post('/auth/role', {}));
              if (r['can_switch'] != true) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Owner mode unlocks after admin approval. See Become a Host + verification notes in Overview.')));
                return;
              }
            } catch (_) {}
          }
          ref.read(roleProvider.notifier).state = v;
        }),
          ]),
        ),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Preferences'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Display currency (cosmetic only — all charges NGN).', style: TextStyle(fontSize: 13, color: Colors.grey)),
        DropdownButton<String>(value: currency, items: const [DropdownMenuItem(value: 'NGN', child: Text('NGN ₦')), DropdownMenuItem(value: 'USD', child: Text('USD \$')), DropdownMenuItem(value: 'GBP', child: Text('GBP £')), DropdownMenuItem(value: 'EUR', child: Text('EUR €'))], onChanged: (v) async {
          if (v == null) return;
          final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
          await api.patch('/account/preferences', {'display_currency': v});
          setState(() => currency = v);
        }),
        const Text('Language (v1 English-first; more locales follow).'),
        DropdownButton<String>(value: language, items: const [DropdownMenuItem(value: 'en', child: Text('English')), DropdownMenuItem(value: 'ha', child: Text('Hausa')), DropdownMenuItem(value: 'yo', child: Text('Yorùbá')), DropdownMenuItem(value: 'ig', child: Text('Igbo'))], onChanged: (v) async {
          if (v == null) return;
          final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
          await api.patch('/account/preferences', {'display_language': v});
          setState(() => language = v);
        }),
          ]),
        ),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Security'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Change password (email users).', style: TextStyle(fontSize: 13, color: Colors.grey)),
        Row(children: [Expanded(child: TextField(controller: pwCur, obscureText: true, decoration: const InputDecoration(hintText: 'Current'))),
          Expanded(child: TextField(controller: pwNew, obscureText: true, decoration: const InputDecoration(hintText: 'New (8+)'))),
          IconButton(icon: const Icon(Icons.key), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            try {
              await api.post('/account/password', {'current_password': pwCur.text, 'new_password': pwNew.text});
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password updated.')));
            } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
          })]),
          ])),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Notifications'),
        const SizedBox(height: 8),
        if (notifications.isEmpty)
          const EmptyState(icon: Icons.notifications_outlined, title: 'No notifications yet', subtitle: 'Booking, payout and message alerts land here.'),
        for (final n in notifications.take(20))
          Card(child: ListTile(title: Text(n['title'] ?? ''), subtitle: Text('${n['event']} · ${n['status']}'))),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Privacy'),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('NDPA: request deletion of your data.', style: TextStyle(fontSize: 13, color: Colors.grey)),
            TextButton(onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post('/account/deletion-request', {});
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deletion request recorded. ID documents purged on admin handling.')));
            }, child: const Text('Request data deletion')),
          ])),
        const SizedBox(height: 16),
        Center(child: TextButton(onPressed: () {
          // Stateless JWT sessions: sign-out drops the local token + role (server
          // holds no session to revoke; a stolen token lives until expiry).
          ref.read(apiProvider).token = null;
          ref.read(sessionProvider.notifier).state = null;
          ref.read(roleProvider.notifier).state = AppRole.guest;
        }, child: const Text('Sign out', style: TextStyle(color: ShortlefyColors.alertTerracotta)))),
      ]));
  }
}
