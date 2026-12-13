import 'package:aqloss/providers/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('in-app title bar shows on Linux only in custom chrome mode', () {
    expect(
      showInAppTitleBar(linux: false, chrome: WindowChrome.native),
      isTrue,
    );
    expect(
      showInAppTitleBar(linux: true, chrome: WindowChrome.native),
      isFalse,
    );
    expect(
      showInAppTitleBar(linux: true, chrome: WindowChrome.custom),
      isTrue,
    );
  });

  test('the old title bar switch migrates to a chrome mode', () async {
    SharedPreferences.setMockInitialValues({'aqloss_show_titlebar': false});
    final off = await SharedPreferences.getInstance();
    expect(storedWindowChrome(off), WindowChrome.native);

    SharedPreferences.setMockInitialValues({'aqloss_show_titlebar': true});
    final on = await SharedPreferences.getInstance();
    expect(storedWindowChrome(on), WindowChrome.custom);
  });

  test('the new chrome setting wins over the legacy switch', () async {
    SharedPreferences.setMockInitialValues({
      'aqloss_show_titlebar': false,
      'aqloss_window_chrome': WindowChrome.custom.index,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(storedWindowChrome(prefs), WindowChrome.custom);
  });
}
