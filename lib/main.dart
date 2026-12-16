import 'package:flutter/material.dart';

import 'app.dart';
import 'ui/core/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appState = AppState();
  await appState.initialize();
  runApp(UmkmKasirApp(appState: appState));
}
