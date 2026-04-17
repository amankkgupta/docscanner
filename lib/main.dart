import 'package:docscan/app/app.dart';
import 'package:docscan/data/services/local_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStorageService.initialize();
  runApp(const ProviderScope(child: DocScanApp()));
}
