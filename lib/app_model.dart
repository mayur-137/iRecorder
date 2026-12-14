import 'dart:async';

import 'package:flutter/widgets.dart';

import 'models.dart';
import 'native.dart';

/// Shared app state. Recorder status and the recording switches come from the Kotlin side; the scheduler,
/// flash and SIM options are a UI preview for now (kept in memory) until their native parts are connected.
class AppModel extends ChangeNotifier {
  Map<String, dynamic> status = {};
  Timer? _poll;
  bool get ready => status.isNotEmpty;
  bool b(String k) => status[k] == true;

  /// The tab shown by the bottom bar (0 Home, 1 Schedule, 2 Flash, 3 Settings).
  final tab = ValueNotifier<int>(0);

  // ---- flash receiving options: UI preview only until the flash feature is built ----
  final Map<String, Object> prefs = {'flashPopups': true, 'flashContactsOnly': true, 'flashLoudRing': true};
  bool pb(String k) => prefs[k] == true;

  void setPref(String k, Object v) {
    prefs[k] = v;
    notifyListeners();
  }

  /// SIMs that can place calls: [{id, label}]. Empty until the phone permission is given.
  List<Map<String, String>> sims = [];
  bool _simsLoaded = false;

  Future<void> loadSims() async {
    final raw = await Native.call<List<Object?>>('getSims');
    if (raw == null) return;
    sims = raw.map((e) => {for (final en in (e as Map).entries) '${en.key}': '${en.value}'}).toList();
    _simsLoaded = sims.isNotEmpty;
    notifyListeners();
  }

  /// Opens the phone's contact picker. Returns {name, number}, or null if cancelled.
  Future<Map<String, String>?> pickContact() async {
    final r = await Native.call<Map<Object?, Object?>>('pickContact');
    if (r == null) return null;
    return {'name': '${r['name'] ?? ''}', 'number': '${r['number'] ?? ''}'};
  }

  /// "SIM 1 · Jio" for a stored simId ("" = the phone's default).
  String simLabel(String id) {
    if (id.isEmpty) return 'Default SIM';
    final i = sims.indexWhere((e) => e['id'] == id);
    return i < 0 ? 'SIM' : 'SIM ${i + 1} · ${sims[i]['label']}';
  }

  // ---- scheduled calls (stored natively, so alarms work while the app is closed) ----
  List<ScheduledCall> scheduled = [];
  bool scheduledLoaded = false;

  Future<void> loadScheduled() async {
    final raw = await Native.call<List<Object?>>('listScheduled');
    if (raw == null) return;
    scheduled = raw.map((e) => ScheduledCall.fromMap(e as Map)).toList();
    scheduledLoaded = true;
    notifyListeners();
  }

  Future<void> saveScheduled(ScheduledCall c) async {
    await Native.call('saveScheduled', c.toMap());
    await loadScheduled();
  }

  Future<void> deleteScheduled(int id) async {
    // Removed from the list at once: a swiped-away row must leave the widget tree in the same frame.
    scheduled = scheduled.where((e) => e.id != id).toList();
    notifyListeners();
    await Native.call('deleteScheduled', {'id': id});
    await loadScheduled();
  }

  /// Put a deleted call back (undo): same data, new id.
  Future<void> restoreScheduled(ScheduledCall c) async {
    await Native.call('saveScheduled', {...c.toMap(), 'id': 0});
    await loadScheduled();
  }

  Future<void> setDone(int id, bool done) async {
    await Native.call('setScheduledDone', {'id': id, 'done': done});
    await loadScheduled();
  }

  Future<void> snooze(int id, int minutes) async {
    await Native.call('snoozeScheduled', {'id': id, 'minutes': minutes});
    await loadScheduled();
  }

  Future<void> skipNext(int id) async {
    await Native.call('skipScheduled', {'id': id});
    await loadScheduled();
  }

  /// Sets the SIM of every scheduled call. Returns how many changed.
  Future<int> setSimForAll(String simId) async {
    final n = await Native.call<int>('setSimForAll', {'simId': simId}) ?? 0;
    await loadScheduled();
    return n;
  }

  /// The SIM id all scheduled calls share, or null when they differ.
  String? get commonSim {
    if (scheduled.isEmpty) return null;
    final first = scheduled.first.simId;
    return scheduled.every((c) => c.simId == first) ? first : null;
  }

  Future<void> callNow(int id) async {
    await Native.call('callScheduledNow', {'id': id});
    await loadScheduled();
  }

  /// Imports the scheduled calls of an iCaller backup file. Returns how many were added, -1 if cancelled.
  Future<int> importBackup() async {
    final n = await Native.call<int>('importBackup') ?? 0;
    await loadScheduled();
    return n;
  }

  /// Not done, soonest first.
  List<ScheduledCall> get upcoming => (scheduled.where((c) => !c.done).toList()..sort((a, b) => a.at.compareTo(b.at)));

  ScheduledCall? get nextUp => upcoming.isEmpty ? null : upcoming.first;

  int pi(String k) => (status[k] as num?)?.toInt() ?? 0;

  // ---- recorder status (real) ----
  void startPolling() {
    _poll?.cancel();
    refresh();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  void stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  int _ticks = 0;

  Future<void> refresh() async {
    final r = await Native.status();
    if (r == null) return;
    status = r;
    notifyListeners();
    // The list changes by itself (a call fires, a redial, a snooze from a notification): reload it every 5 s.
    if (!scheduledLoaded || ++_ticks % 5 == 0) loadScheduled();
    if (!_simsLoaded && _ticks % 3 == 0 && b('phonePerm')) loadSims();
  }

  Future<void> call(String method, [Map<String, dynamic>? args]) async {
    await Native.call(method, args);
    refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    tab.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppModel> {
  const AppScope({super.key, required AppModel model, required super.child}) : super(notifier: model);

  static AppModel of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
