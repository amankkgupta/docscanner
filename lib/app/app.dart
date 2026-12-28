import 'package:docscan/app/scanner_route_observer.dart';
import 'package:docscan/core/theme/app_theme.dart';
import 'package:docscan/features/home/presentation/screens/main_shell_screen.dart';
import 'package:material_ui/material_ui.dart';

class DocScanApp extends StatelessWidget {
  const DocScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocScan',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      navigatorObservers: [scannerRouteObserver],
      home: const MainShellScreen(),
    );
  }
}
