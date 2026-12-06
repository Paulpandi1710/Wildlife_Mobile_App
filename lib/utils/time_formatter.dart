import 'package:intl/intl.dart';

String formatAlertTimestampIst(String rawTimestamp) {
  final text = rawTimestamp.trim();
  var utcText = text;
  final timeSeparator = text.indexOf('T');
  if (timeSeparator >= 0) {
    final timePortion = text.substring(timeSeparator + 1);
    final hasOffset =
        timePortion.endsWith('Z') ||
        timePortion.contains('+') ||
        timePortion.contains('-');
    if (!hasOffset) utcText = '${text}Z';
  }

  final parsed = DateTime.tryParse(utcText);
  if (parsed == null) return text;
  final ist = parsed.toUtc().add(const Duration(hours: 5, minutes: 30));
  return '${DateFormat('dd MMM yyyy • hh:mm a').format(ist)} IST';
}
