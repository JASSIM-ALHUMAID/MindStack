import 'dart:convert';

import 'package:drift/drift.dart';

/// Stores multiple-choice options as a JSON array of strings.
class ChoicesConverter extends TypeConverter<List<String>, String> {
  const ChoicesConverter();

  @override
  List<String> fromSql(String fromDb) => [
    for (final choice in jsonDecode(fromDb) as List<Object?>) choice! as String,
  ];

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

/// Stores a calendar day as `YYYY-MM-DD` text and reads it back as local
/// midnight, so a date never shifts across time zones.
class DateOnlyConverter extends TypeConverter<DateTime, String> {
  const DateOnlyConverter();

  @override
  DateTime fromSql(String fromDb) {
    final parts = fromDb.split('-');
    if (parts.length != 3) {
      throw FormatException('Expected YYYY-MM-DD', fromDb);
    }
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  @override
  String toSql(DateTime value) {
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
