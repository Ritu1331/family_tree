import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/family_provider.dart';
import 'screens/app_shell.dart';
import 'utils/app_constants.dart';
import 'utils/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyFamilyApp());
}

/// Root application widget for MyFamily – Offline Family Tree.
class MyFamilyApp extends StatelessWidget {
  const MyFamilyApp({
    super.key,
    this.providerOverride,
  });

  final FamilyProvider? providerOverride;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<FamilyProvider>(
      create: (_) {
        final provider = providerOverride ?? FamilyProvider();
        if (!provider.hasLoaded) {
          provider.loadFamilyData();
        }
        return provider;
      },
      child: MaterialApp(
        title: '${AppConstants.appName} – ${AppConstants.appTagline}',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const AppShell(),
      ),
    );
  }
}
