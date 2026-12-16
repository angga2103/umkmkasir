import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'ui/core/app_shell.dart';
import 'ui/core/app_state.dart';

class UmkmKasirApp extends StatelessWidget {
  const UmkmKasirApp({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>.value(
      value: appState,
      child: Consumer<AppState>(
        builder: (context, state, _) {
          return MaterialApp(
            title: 'Kasir UMKM Cepat',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode:
                state.settings.darkMode ? ThemeMode.dark : ThemeMode.light,
            home: state.initialized
                ? const AppShell()
                : const Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text('Menyiapkan Kasir UMKM...'),
                        ],
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
