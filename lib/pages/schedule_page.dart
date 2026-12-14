import 'dart:async';

import 'package:flutter/material.dart';

import '../app_model.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'schedule_sheet.dart';

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  int _seg = 0; // 0 upcoming, 1 repeating, 2 done
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _hms(Duration d) {
    if (d.isNegative) return '00:00:00';
    if (d.inHours >= 100) return '${d.inDays} DAYS';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final now = DateTime.now();
    final upcoming = m.upcoming;
    final next = upcoming.isEmpty ? null : upcoming.first;
    final repeating = upcoming.where((c) => c.repeating).toList();
    final done = m.scheduled.where((c) => c.done).toList()..sort((a, b) => b.at.compareTo(a.at));
    final list = switch (_seg) { 0 => upcoming.where((c) => c != next).toList(), 1 => repeating, _ => done };

    return PageShell(
      title: 'SCHEDULE',
      trailing: NIconButton(icon: Icons.add_rounded, tooltip: 'New call', filled: true, size: 44, onTap: () => showScheduleSheet(context, m)),
      children: [
        if (next != null) _NextCard(call: next, model: m, time: _hms(next.at.difference(now))),
        const SizedBox(height: 16),
        _Tabs(selected: _seg, counts: [upcoming.length, repeating.length, done.length], onChanged: (i) => setState(() => _seg = i)),
        if (list.isEmpty && next == null && m.scheduledLoaded)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 56),
            child: Column(children: [
              Text('00', style: N.dm(64, color: N.line)),
              const SizedBox(height: 10),
              Text('Nothing scheduled', style: N.tx(17, w: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Tap + to plan a call or a reminder', style: N.tx(13, color: N.muted)),
              const SizedBox(height: 18),
              NButton('Import from iCaller', outline: true, height: 46, onTap: () async {
                final n = await m.importBackup();
                if (context.mounted && n >= 0) previewSnack(context, n == 0 ? 'Nothing new to import' : 'Imported $n scheduled calls');
              }),
            ]),
          ),
        ..._grouped(context, m, list, now),
        if (_seg == 2 && done.isNotEmpty) ...[
          const SizedBox(height: 14),
          Center(
            child: GestureDetector(
              onTap: () {
                for (final c in done) {
                  m.deleteScheduled(c.id);
                }
              },
              child: Text('CLEAR DONE', style: N.mono(color: N.fg)),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _grouped(BuildContext context, AppModel m, List<ScheduledCall> list, DateTime now) {
    final out = <Widget>[];
    String? last;
    for (final c in list) {
      final label = _seg == 1 ? repeatLabel(c) : dayLabel(c.at, now);
      if (label != last) {
        out.add(NLabel(label, padding: const EdgeInsets.fromLTRB(6, 18, 0, 10)));
        last = label;
      }
      out.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: _Row(call: c, model: m)));
    }
    return out;
  }
}

class _Tabs extends StatelessWidget {
  final int selected;
  final List<int> counts;
  final ValueChanged<int> onChanged;

  const _Tabs({required this.selected, required this.counts, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const names = ['Upcoming', 'Repeating', 'Done'];
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: N.line2))),
      child: Row(children: [
        for (var i = 0; i < names.length; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(i),
            child: Container(
              margin: const EdgeInsets.only(right: 22),
              padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == selected ? N.fg : Colors.transparent, width: 2))),
              child: Row(children: [
                Text(names[i].toUpperCase(), style: N.mono(color: i == selected ? N.fg : N.muted)),
                const SizedBox(width: 6),
                Text('${counts[i]}', style: N.dm(15, color: i == selected ? N.fg : N.muted)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// The soonest call: big card with a live countdown and the main actions.
class _NextCard extends StatelessWidget {
  final ScheduledCall call;
  final AppModel model;
  final String time;

  const _NextCard({required this.call, required this.model, required this.time});

  @override
  Widget build(BuildContext context) => NCard(
        radius: 32,
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          NLabel(call.auto ? 'Next call' : 'Next reminder', color: N.red),
          const SizedBox(height: 6),
          Text(call.title, style: N.tx(30, w: FontWeight.w700, height: 1.1)),
          const SizedBox(height: 2),
          Text(call.number, style: N.mono(spacing: 0.6)),
          const SizedBox(height: 14),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(time, style: N.dm(52, height: 1.1))),
          const SizedBox(height: 4),
          Text(
            '${dayLabel(call.at, DateTime.now())}, ${fmtTime(call.at)}'
            '${call.auto && model.sims.isNotEmpty ? ' · ${model.simLabel(call.simId)}' : ''}'
            '${call.note.isEmpty ? '' : ' · ${call.note}'}',
            style: N.tx(13, color: N.soft),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: NButton('Call now', icon: Icons.call_rounded, height: 48, onTap: () => model.callNow(call.id)),
            ),
            const SizedBox(width: 10),
            NIconButton(icon: Icons.snooze_rounded, tooltip: 'Snooze 10 min', onTap: () => model.snooze(call.id, 10)),
            const SizedBox(width: 10),
            NIconButton(icon: Icons.edit_outlined, tooltip: 'Edit', onTap: () => showScheduleSheet(context, model, existing: call)),
          ]),
        ]),
      );
}

/// One call in a list: swipe right = done, swipe left = delete (undo), tap to edit.
class _Row extends StatelessWidget {
  final ScheduledCall call;
  final AppModel model;

  const _Row({required this.call, required this.model});

  @override
  Widget build(BuildContext context) {
    final tags = [
      if (!call.auto) 'Reminder',
      if (call.repeating) repeatLabel(call),
      if (call.speaker) 'Speaker',
      if (call.auto && model.sims.isNotEmpty) model.simLabel(call.simId),
    ];
    return Dismissible(
      key: ValueKey(call.id),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        decoration: BoxDecoration(border: Border.all(color: N.fg), borderRadius: BorderRadius.circular(24)),
        child: Icon(call.done ? Icons.undo_rounded : Icons.check_rounded, color: N.fg),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(border: Border.all(color: N.red), borderRadius: BorderRadius.circular(24)),
        child: const Icon(Icons.delete_outline_rounded, color: N.red),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          model.setDone(call.id, !call.done);
          return false;
        }
        return true;
      },
      onDismissed: (_) {
        model.deleteScheduled(call.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('Deleted ${call.title}'),
            action: SnackBarAction(label: 'UNDO', textColor: N.red, onPressed: () => model.restoreScheduled(call)),
          ));
      },
      child: NCard(
        radius: 24,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        onTap: () => showScheduleSheet(context, model, existing: call),
        child: Row(children: [
          SizedBox(
            width: 104,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_h12(call.at), style: N.dm(26, color: call.done ? N.muted : N.fg)),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(call.at.hour < 12 ? 'AM' : 'PM', style: N.mono(size: 10, color: call.done ? N.muted : N.soft, spacing: 0.6)),
              ),
            ]),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(call.title,
                  style: N.tx(16, w: FontWeight.w700).copyWith(decoration: call.done ? TextDecoration.lineThrough : null, color: call.done ? N.muted : N.fg)),
              if (tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(tags.join(' · ').toUpperCase(), style: N.mono(spacing: 0.6, size: 10))),
            ]),
          ),
          if (call.repeating && !call.done)
            NIconButton(icon: Icons.skip_next_rounded, tooltip: 'Skip next', size: 36, onTap: () => model.skipNext(call.id)),
        ]),
      ),
    );
  }

  /// 12-hour clock, e.g. 06:45 (AM / PM is shown next to it).
  String _h12(DateTime t) => '${(t.hour % 12 == 0 ? 12 : t.hour % 12).toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
