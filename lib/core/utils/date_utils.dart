import 'package:intl/intl.dart';

class AppDateUtils {
  const AppDateUtils._();

  static final DateFormat _cardFormat = DateFormat('dd MMM yyyy, hh:mm a');

  static String formatCardDate(DateTime dateTime) {
    return _cardFormat.format(dateTime);
  }
}
