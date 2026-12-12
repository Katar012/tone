import 'package:intl/intl.dart';

/// A civil day. UTC arithmetic here prevents daylight-saving gaps; this is
/// never interpreted as an instant when assigning a workout.
final class CalendarDate implements Comparable<CalendarDate> {
  CalendarDate(int year, int month, int day)
    : _value = DateTime.utc(year, month, day);

  factory CalendarDate.fromLocal(DateTime date) =>
      CalendarDate(date.year, date.month, date.day);

  factory CalendarDate.parse(String iso) {
    final value = CalendarDate.fromLocal(DateTime.parse(iso));
    if (value.iso != iso) throw FormatException('Invalid civil date', iso);
    return value;
  }

  final DateTime _value;

  int get weekday => _value.weekday;
  int get year => _value.year;
  int get month => _value.month;
  int get day => _value.day;
  String get iso => _value.toIso8601String().substring(0, 10);
  DateTime get local => DateTime(year, month, day);
  CalendarDate add(int days) => CalendarDate(year, month, day + days);
  int daysSince(CalendarDate other) => _value.difference(other._value).inDays;
  String format(DateFormat format) => format.format(_value);

  @override
  int compareTo(CalendarDate other) => _value.compareTo(other._value);

  @override
  bool operator ==(Object other) =>
      other is CalendarDate && _value == other._value;

  @override
  int get hashCode => _value.hashCode;
}
