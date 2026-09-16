import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';

final apiProvider = Provider<ApiClient>((_) => ApiClient());
final sessionProvider = StateProvider<String?>((_) => null);
// Role switcher (§7.1): one account holds guest + owner profile; UI switches, never duplicates accounts.
final roleProvider = StateProvider<AppRole>((_) => AppRole.guest);
enum AppRole { guest, owner, admin }
