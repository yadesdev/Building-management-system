import 'package:shared_preferences/shared_preferences.dart';

class RememberedLoginService {
  static const _rememberedSessionKey = 'remembered_session';

  static Future<bool> isRemembered() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_rememberedSessionKey) ?? false;
  }

  static Future<void> setRemembered(bool remembered) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_rememberedSessionKey, remembered);
    if (!saved) {
      throw StateError('Could not save the remember-me setting.');
    }
  }

  static Future<void> clear() => setRemembered(false);
}
