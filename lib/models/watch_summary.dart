import 'audit_event.dart';
import 'monitored_service.dart';

/// What the watch says, most urgent first.
enum WatchState { notWatching, empty, off, stopped, checking, allRunning }

WatchState watchState(List<MonitoredService> services, {required bool ready}) {
  if (!ready) return WatchState.notWatching;
  if (services.isEmpty) return WatchState.empty;
  final enabled = services.where((s) => s.enabled);
  if (enabled.isEmpty) return WatchState.off;
  if (enabled.any((s) => s.state == ServiceState.crashed)) {
    return WatchState.stopped;
  }
  if (enabled.every((s) => s.state == ServiceState.unknown)) {
    return WatchState.checking;
  }
  return WatchState.allRunning;
}

/// Quarter hours on a 24-hour clock face.
const clockSlotCount = 96;

int clockSlot(DateTime time) => time.hour * 4 + time.minute ~/ 15;

/// How far round from now a quarter hour of the day sits, from 0 to 1. The
/// dial puts its tick there.
double slotAge(int slot, DateTime now) =>
    ((slot - clockSlot(now) - 1) % clockSlotCount) / clockSlotCount;

/// A time of day given as minutes from midnight.
String clockTimeOfMinute(int minutes) =>
    clockTime(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

/// Days on the calendar between two times. Counted in UTC, so that a clock
/// change does not shift them.
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// As the dial tells it, whatever the phone's own setting.
String clockTime(DateTime time) => '${'${time.hour}'.padLeft(2, '0')}:'
    '${'${time.minute}'.padLeft(2, '0')}';

/// The start of the 24 hours that end with the quarter hour of [now]. Whole
/// slots only, or yesterday's share of this quarter hour would read as new.
DateTime clockStart(DateTime now) =>
    DateTime(now.year, now.month, now.day, now.hour, now.minute ~/ 15 * 15)
        .subtract(const Duration(hours: 23, minutes: 45));

/// Restarts from the 24 h up to [now], by quarter hour of the day.
List<List<AuditEvent>> clockSlots(Iterable<AuditEvent> events, DateTime now) {
  final slots = List.generate(clockSlotCount, (_) => <AuditEvent>[]);
  final from = clockStart(now);
  for (final event in events) {
    if (!event.timestamp.isBefore(from) && !event.timestamp.isAfter(now)) {
      slots[clockSlot(event.timestamp)].add(event);
    }
  }
  return slots;
}
