import 'package:hive_flutter/hive_flutter.dart';

class LocalStorageService {
  const LocalStorageService._();

  static const sessionsBoxName = 'scanner_sessions';

  static Future<void> initialize() async {
    await Hive.initFlutter();
    await Hive.openBox<Map>(sessionsBoxName);
  }

  static Box<Map> get sessionsBox => Hive.box<Map>(sessionsBoxName);
}
