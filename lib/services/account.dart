import 'package:shared_preferences/shared_preferences.dart';

import 'insider.dart';
import 'system_channel.dart';

/// Optional Google sign-in. Nothing in the app depends on it: the adhan works
/// without an account and without the net.
class Account {
  /// Web client id of Miqat's own Firebase project (miqat-52410). Empty would
  /// hide sign-in everywhere.
  static const webClientId =
      '173093760542-9abitk8er5anea2s8f98u4acgrk4sd69.apps.googleusercontent.com';

  static bool get enabled =>
      webClientId.isNotEmpty || const bool.fromEnvironment('SCREENS');

  static Future<String?> email() async =>
      (await SharedPreferences.getInstance()).getString('account_email');

  /// Null on success, otherwise what to tell the user.
  static Future<String?> signIn() async {
    final r = await SystemChannel.googleSignIn(webClientId);
    final email = r['email'];
    if (email == null) {
      Insider.count('signin_failed');
      return r['error'] ?? 'معرفناش ندخل. جرّب تاني.';
    }
    await Insider.init();
    Insider.user(email);
    Insider.count('signin_ok');
    await (await SharedPreferences.getInstance())
        .setString('account_email', email);
    return null;
  }

  static Future<void> signOut() async {
    await (await SharedPreferences.getInstance()).remove('account_email');
    Insider.user('');
    await SystemChannel.googleSignOut();
  }
}
