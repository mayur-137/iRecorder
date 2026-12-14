/// How a scheduled call repeats.
enum Repeat { none, day, week, month, every }

/// A scheduled call. For a repeating call [at] always holds the next time it fires.
class ScheduledCall {
  final int id;
  final String number;
  final String name;
  final String note;
  final DateTime at;

  /// true = dials by itself (after a countdown), false = only a reminder.
  final bool auto;
  final bool speaker;
  final bool done;
  final String simId; // "" = default SIM
  final Repeat repeat;
  final Set<int> days; // Monday = 1 .. Sunday = 7, used by Repeat.week
  final int monthDay; // 1..31 (31 = last day), used by Repeat.month
  final int every; // N days, used by Repeat.every

  const ScheduledCall({
    required this.id,
    required this.number,
    this.name = '',
    this.note = '',
    required this.at,
    this.auto = true,
    this.speaker = false,
    this.done = false,
    this.simId = '',
    this.repeat = Repeat.none,
    this.days = const {},
    this.monthDay = 1,
    this.every = 2,
  });

  bool get repeating => repeat != Repeat.none;

  static Repeat _repeatFrom(String s) => switch (s) {
        'day' => Repeat.day,
        'week' => Repeat.week,
        'month' => Repeat.month,
        'every' => Repeat.every,
        _ => Repeat.none,
      };

  /// From the Kotlin side (`ScheduledCalls.asMaps`).
  factory ScheduledCall.fromMap(Map m) => ScheduledCall(
        id: (m['id'] as num).toInt(),
        number: '${m['number'] ?? ''}',
        name: '${m['name'] ?? ''}',
        note: '${m['note'] ?? ''}',
        at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num).toInt()),
        auto: m['auto'] == true,
        speaker: m['speaker'] == true,
        done: m['done'] == true,
        simId: '${m['simId'] ?? ''}',
        repeat: _repeatFrom('${m['repeat'] ?? ''}'),
        days: '${m['days'] ?? ''}'.split(',').map((e) => int.tryParse(e.trim())).whereType<int>().toSet(),
        monthDay: (m['monthDay'] as num?)?.toInt() ?? 1,
        every: (m['every'] as num?)?.toInt() ?? 2,
      );

  /// For the Kotlin side (`ScheduledCalls.put`). id 0 = new.
  Map<String, Object?> toMap() => {
        'id': id,
        'number': number,
        'name': name,
        'note': note,
        'at': at.millisecondsSinceEpoch,
        'auto': auto,
        'speaker': speaker,
        'done': done,
        'simId': simId,
        'repeat': switch (repeat) { Repeat.none => '', Repeat.day => 'day', Repeat.week => 'week', Repeat.month => 'month', Repeat.every => 'every' },
        'days': (days.toList()..sort()).join(','),
        'monthDay': monthDay,
        'every': every,
      };
  String get title => name.isNotEmpty ? name : number;

  ScheduledCall copyWith({
    String? number,
    String? name,
    String? note,
    DateTime? at,
    bool? auto,
    bool? speaker,
    bool? done,
    String? simId,
    Repeat? repeat,
    Set<int>? days,
    int? monthDay,
    int? every,
  }) =>
      ScheduledCall(
        id: id,
        number: number ?? this.number,
        name: name ?? this.name,
        note: note ?? this.note,
        at: at ?? this.at,
        auto: auto ?? this.auto,
        speaker: speaker ?? this.speaker,
        done: done ?? this.done,
        simId: simId ?? this.simId,
        repeat: repeat ?? this.repeat,
        days: days ?? this.days,
        monthDay: monthDay ?? this.monthDay,
        every: every ?? this.every,
      );

  /// First time after [after] this call repeats at (time of day comes from [at]).
  DateTime nextAfter(DateTime after) {
    DateTime onDay(DateTime d) => DateTime(d.year, d.month, d.day, at.hour, at.minute);
    switch (repeat) {
      case Repeat.none:
        return at;
      case Repeat.day:
        var d = onDay(after);
        while (!d.isAfter(after)) {
          d = d.add(const Duration(days: 1));
        }
        return d;
      case Repeat.week:
        final wanted = days.isEmpty ? {at.weekday} : days;
        var d = onDay(after);
        for (var i = 0; i < 9; i++) {
          if (d.isAfter(after) && wanted.contains(d.weekday)) return d;
          d = onDay(d.add(const Duration(days: 1)));
        }
        return after.add(const Duration(days: 1));
      case Repeat.month:
        for (var m = 0; m < 14; m++) {
          final first = DateTime(after.year, after.month + m, 1);
          final last = DateTime(first.year, first.month + 1, 0).day;
          final d = DateTime(first.year, first.month, monthDay > last ? last : monthDay, at.hour, at.minute);
          if (d.isAfter(after)) return d;
        }
        return after.add(const Duration(days: 30));
      case Repeat.every:
        final step = every.clamp(1, 365);
        var d = at;
        while (!d.isAfter(after)) {
          d = d.add(Duration(days: step));
        }
        return d;
    }
  }
}

/// Small formatting helpers (no intl package).
String fmtTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String weekdayName(int w) => _weekdays[(w - 1) % 7];

String fmtDate(DateTime t) => '${t.day} ${_months[t.month - 1]}';

String dayLabel(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(t.year, t.month, t.day);
  final diff = d.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return '${weekdayName(t.weekday)}, ${fmtDate(t)}';
}

/// "in 2h 15m", "in 5m 12s", "in 3d 4h", "due now".
String fmtIn(Duration d) {
  if (d.isNegative || d.inSeconds < 1) return 'due now';
  if (d.inDays >= 1) return 'in ${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours >= 1) return 'in ${d.inHours}h ${d.inMinutes % 60}m';
  if (d.inMinutes >= 1) return 'in ${d.inMinutes}m ${d.inSeconds % 60}s';
  return 'in ${d.inSeconds}s';
}

String repeatLabel(ScheduledCall c) => switch (c.repeat) {
      Repeat.none => '',
      Repeat.day => 'Every day',
      Repeat.week => c.days.length == 5 && !c.days.contains(6) && !c.days.contains(7)
          ? 'Weekdays'
          : (c.days.toList()..sort()).map(weekdayName).join(' '),
      Repeat.month => c.monthDay == 31 ? 'Monthly, last day' : 'Monthly, day ${c.monthDay}',
      Repeat.every => 'Every ${c.every} days',
    };
