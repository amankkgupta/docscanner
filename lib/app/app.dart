import 'package:docscan/core/theme/app_theme.dart';
import 'package:docscan/features/home/presentation/screens/main_shell_screen.dart';
import 'package:flutter/material.dart';

class DocScanApp extends StatelessWidget {
  const DocScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocScan',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainShellScreen(),
    );
  }
}
