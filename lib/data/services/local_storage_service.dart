import 'package:hive_flutter/hive_flutter.dart';

class LocalStorageService {
  const LocalStorageService._();

  static const sessionsBoxName = 'scanner_sessions';

  static bool get isInitialized => Hive.isBoxOpen(sessionsBoxName);

  static Future<void> initialize() async {
    if (isInitialized) return;
    await Hive.initFlutter();
    await Hive.openBox<Map>(sessionsBoxName);
  }

  static Box<Map> get sessionsBox => Hive.box<Map>(sessionsBoxName);
}
