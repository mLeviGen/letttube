import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } on Exception catch (error) {
    debugPrint('Unable to load LettTube preferences: $error');
  }
  runApp(LettTubeApp(preferences: preferences));
}
