import 'package:flutter/material.dart';

import '../app_model.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Bottom sheet to add or edit a scheduled call.
Future<void> showScheduleSheet(BuildContext context, AppModel model, {ScheduledCall? existing, String number = '', String name = ''}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: N.bg,
    barrierColor: const Color(0xE60A0A0A),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      side: BorderSide(color: N.line),
    ),
    builder: (_) => _ScheduleSheet(model: model, existing: existing, number: number, name: name),
  );
}

class _ScheduleSheet extends StatefulWidget {
  final AppModel model;
  final ScheduledCall? existing;
  final String number;
  final String name;

  const _ScheduleSheet({required this.model, this.existing, this.number = '', this.name = ''});

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  late final TextEditingController _number;
  late final TextEditingController _name;
  late final TextEditingController _note;
  late DateTime _at;
  late bool _auto;
  late bool _speaker;
  late Repeat _repeat;
  late Set<int> _days;
  late int _monthDay;
  late int _every;
  String _sim = '';

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _number = TextEditingController(text: e?.number ?? widget.number);
    _name = TextEditingController(text: e?.name ?? widget.name);
    _note = TextEditingController(text: e?.note ?? '');
    _at = e?.at ?? DateTime.now().add(const Duration(hours: 1));
    _auto = e?.auto ?? true;
    _speaker = e?.speaker ?? false;
    _repeat = e?.repeat ?? Repeat.none;
    _days = {...?e?.days};
    _monthDay = e?.monthDay ?? _at.day;
    _every = e?.every ?? 2;
    _sim = e?.simId ?? '';
  }

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  void _preset(Duration d) => setState(() => _at = DateTime.now().add(d));

  void _evening() {
    final n = DateTime.now();
    var t = DateTime(n.year, n.month, n.day, 19, 0);
    if (!t.isAfter(n)) t = t.add(const Duration(days: 1));
    setState(() => _at = t);
  }

  ThemeData _pickerTheme(BuildContext c) => Theme.of(c).copyWith(
        colorScheme: const ColorScheme.dark(primary: N.fg, onPrimary: N.bg, surface: Color(0xFF111111), onSurface: N.fg),
      );

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
      builder: (c, w) => Theme(data: _pickerTheme(c), child: w!),
    );
    if (d != null) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
      builder: (c, w) => Theme(data: _pickerTheme(c), child: w!),
    );
    if (t != null) setState(() => _at = DateTime(_at.year, _at.month, _at.day, t.hour, t.minute));
  }

  void _save() {
    final number = _number.text.trim();
    if (number.isEmpty) {
      previewSnack(context, 'Enter a number');
      return;
    }
    var c = ScheduledCall(
      id: widget.existing?.id ?? 0,
      number: number,
      name: _name.text.trim(),
      note: _note.text.trim(),
      at: _at,
      auto: _auto,
      speaker: _speaker,
      simId: _sim,
      repeat: _repeat,
      days: _days,
      monthDay: _monthDay,
      every: _every,
    );
    // A repeating call always holds its next time: if the chosen time already passed, move to the next one.
    if (c.repeating && !c.at.isAfter(DateTime.now())) c = c.copyWith(at: c.nextAfter(DateTime.now()));
    widget.model.saveScheduled(c);
    Navigator.pop(context);
  }

  Widget _field(String label, TextEditingController c, {TextInputType? type, double flex = 1}) => Expanded(
        flex: (flex * 10).round(),
        child: Container(
          height: 56,
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          decoration: BoxDecoration(border: Border.all(color: N.line), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: N.mono(size: 9)),
            Expanded(
              child: TextField(
                controller: c,
                keyboardType: type,
                style: N.tx(15),
                cursorColor: N.red,
                decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.only(top: 2)),
              ),
            ),
          ]),
        ),
      );

  Widget _pick(String text, String tag, VoidCallback onTap, {bool dm = false}) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(border: Border.all(color: N.line), borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(child: Text(text, style: dm ? N.dm(22) : N.tx(15))),
              Text(tag.toUpperCase(), style: N.mono(size: 9)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final h12 = _at.hour % 12 == 0 ? 12 : _at.hour % 12;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: N.chipLine, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Text(editing ? 'EDIT CALL' : 'NEW CALL', style: N.dm(28)),
          const SizedBox(height: 16),
          Row(children: [
            _field('Number', _number, type: TextInputType.phone, flex: 1.25),
            const SizedBox(width: 10),
            _field('Name', _name),
            const SizedBox(width: 10),
            NIconButton(
              icon: Icons.contacts_outlined,
              tooltip: 'Choose from contacts',
              size: 56,
              onTap: () async {
                final c = await widget.model.pickContact();
                if (c != null && mounted) {
                  setState(() {
                    _number.text = c['number']!;
                    _name.text = c['name']!;
                  });
                }
              },
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            _pick(dayLabel(_at, DateTime.now()), 'Date', _pickDate),
            const SizedBox(width: 10),
            _pick('$h12:${_at.minute.toString().padLeft(2, '0')}', _at.hour < 12 ? 'AM' : 'PM', _pickTime, dm: true),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            NChip('In 30 min', onTap: () => _preset(const Duration(minutes: 30))),
            NChip('In 1 hour', onTap: () => _preset(const Duration(hours: 1))),
            NChip('This evening', onTap: _evening),
            NChip('Tomorrow', onTap: () => _preset(const Duration(days: 1))),
          ]),
          const SizedBox(height: 12),
          Row(children: [_field('Note', _note)]),
          const SizedBox(height: 16),
          NSegments(labels: const ['Dial by itself', 'Remind me'], selected: _auto ? 0 : 1, onChanged: (i) => setState(() => _auto = i == 0)),
          if (_auto) ...[
            const SizedBox(height: 6),
            NRow('Speaker on', sub: 'Best effort. A 5 s countdown with Call now / Cancel comes first.', trailing: NSwitch(value: _speaker, onChanged: (v) => setState(() => _speaker = v))),
          ],
          if (_auto && widget.model.sims.length > 1) ...[
            const SizedBox(height: 14),
            const NLabel('Call from'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              NChip('Default', selected: _sim.isEmpty, onTap: () => setState(() => _sim = '')),
              for (var i = 0; i < widget.model.sims.length; i++)
                NChip('SIM ${i + 1} · ${widget.model.sims[i]['label']}',
                    selected: _sim == widget.model.sims[i]['id'], onTap: () => setState(() => _sim = widget.model.sims[i]['id']!)),
            ]),
          ],
          const SizedBox(height: 14),
          const NLabel('Repeat'),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (r, label) in const [
              (Repeat.none, 'Once'),
              (Repeat.day, 'Daily'),
              (Repeat.week, 'Days of week'),
              (Repeat.month, 'Monthly'),
              (Repeat.every, 'Every N days'),
            ])
              NChip(label, selected: _repeat == r, onTap: () => setState(() {
                    _repeat = r;
                    if (r == Repeat.week && _days.isEmpty) _days = {_at.weekday};
                  })),
          ]),
          if (_repeat == Repeat.week) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var d = 1; d <= 7; d++) NChip(weekdayName(d), selected: _days.contains(d), onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d))),
              NChip('Mon-Fri', onTap: () => setState(() => _days = {1, 2, 3, 4, 5})),
            ]),
          ],
          if (_repeat == Repeat.month)
            NRow('On day', sub: _monthDay == 31 ? 'Last day of the month' : null, trailing: Stepper3(value: _monthDay, min: 1, max: 31, onChanged: (v) => setState(() => _monthDay = v))),
          if (_repeat == Repeat.every)
            NRow('Every', trailing: Stepper3(value: _every, min: 1, max: 365, suffix: 'D', onChanged: (v) => setState(() => _every = v))),
          const SizedBox(height: 18),
          NButton(editing ? 'Save changes' : 'Schedule', onTap: _save),
        ]),
      ),
    );
  }
}
