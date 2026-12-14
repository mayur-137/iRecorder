import 'dart:convert';

import 'package:flutter/material.dart';

import '../app_model.dart';
import '../theme.dart';
import '../widgets.dart';

class FlashPage extends StatefulWidget {
  const FlashPage({super.key});

  @override
  State<FlashPage> createState() => _FlashPageState();
}

class _FlashPageState extends State<FlashPage> {
  final _to = TextEditingController();
  final _text = TextEditingController();
  int _alert = 0; // 0 pop-up, 1 vibrate, 2 loud ring
  int _volume = 7; // 1..10, sent as 10..100 %
  bool _anon = false;

  static const _templates = ['Call me back', 'Urgent, please call back', 'Where are you?'];
  static const _maxBytes = 120;

  @override
  void dispose() {
    _to.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Length of the message in UTF-8 bytes (what goes into the data message).
  int get _bytes => utf8.encode(_text.text).length;

  String get _alertName => const ['pop-up', 'vibrate', 'loud ring'][_alert];

  void _send() {
    if (_to.text.trim().isEmpty) {
      previewSnack(context, 'Enter a number');
      return;
    }
    previewSnack(context, 'Preview: would send a $_alertName flash${_anon ? ' (anonymous)' : ''} to ${_to.text.trim()}');
  }

  Widget _alertTile(int i, String label, IconData icon) {
    final on = _alert == i;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _alert = i),
        child: Container(
          height: 84,
          margin: EdgeInsets.only(left: i == 0 ? 0 : 5, right: i == 2 ? 0 : 5),
          decoration: BoxDecoration(color: on ? N.fg : null, border: on ? null : Border.all(color: N.line), borderRadius: BorderRadius.circular(24)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 22, color: on ? N.bg : N.fg),
            const SizedBox(height: 8),
            Text(label.toUpperCase(), style: N.mono(color: on ? N.bg : N.fg)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final over = _bytes > _maxBytes;
    return PageShell(
      title: 'FLASH',
      children: [
        Text(
          'Rings or alerts another phone that runs iRecorder. Sent as a hidden data message: it never shows in a messaging app.',
          style: N.tx(13, color: N.soft, height: 1.45),
        ),
        const SizedBox(height: 12),
        NCard(
          radius: 18,
          border: N.chipLine,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            const Icon(Icons.info_outline_rounded, size: 18, color: N.muted),
            const SizedBox(width: 10),
            Expanded(child: Text('PREVIEW: sending and receiving are not connected yet (coming in the next version).', style: N.mono(size: 10))),
          ]),
        ),
        const SizedBox(height: 16),
        NCard(
          radius: 20,
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TO', style: N.mono(size: 9)),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _to,
                  keyboardType: TextInputType.phone,
                  style: N.tx(15),
                  cursorColor: N.red,
                  decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Number or contact name', hintStyle: N.tx(15, color: N.dim)),
                ),
              ),
              IconButton(
                tooltip: 'Contacts',
                onPressed: () async {
                  final c = await AppScope.of(context).pickContact();
                  if (c != null) setState(() => _to.text = c['number']!);
                },
                icon: const Icon(Icons.contacts_outlined, size: 22, color: N.fg),
              ),
            ]),
          ]),
        ),
        const Section('Alert on their phone'),
        Row(children: [
          _alertTile(0, 'Pop-up', Icons.web_asset_rounded),
          _alertTile(1, 'Vibrate', Icons.vibration_rounded),
          _alertTile(2, 'Loud ring', Icons.notifications_active_outlined),
        ]),
        if (_alert == 2) ...[
          const SizedBox(height: 12),
          NCard(
            radius: 22,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const NLabel('Volume'), const Spacer(), Text('${_volume * 10}%', style: N.dm(18))]),
              const SizedBox(height: 10),
              Row(children: [
                for (var i = 1; i <= 10; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _volume = i),
                      child: Container(
                        height: 16,
                        margin: EdgeInsets.only(right: i == 10 ? 0 : 6),
                        decoration: BoxDecoration(color: i <= _volume ? N.fg : N.line, borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              Text('Rings a few seconds even on silent, only if you are in their contacts.', style: N.tx(11.5, color: N.muted)),
            ]),
          ),
        ],
        const Section('Message'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _templates) NChip(t, selected: _text.text == t, onTap: _anon ? null : () => setState(() => _text.text = t)),
        ]),
        const SizedBox(height: 12),
        NCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: _text,
              enabled: !_anon,
              minLines: 2,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              style: N.tx(15),
              cursorColor: N.red,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                hintText: _anon ? 'Anonymous: no text is sent' : 'Write a short message (optional)',
                hintStyle: N.tx(15, color: N.dim),
              ),
            ),
            Align(alignment: Alignment.centerRight, child: Text('$_bytes / $_maxBytes B', style: N.mono(size: 9, color: over ? N.red : N.muted))),
          ]),
        ),
        const SizedBox(height: 12),
        NCard(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: NRow('Anonymous',
              sub: 'Ring only, no name or text',
              trailing: NSwitch(
                value: _anon,
                onChanged: (v) => setState(() {
                  _anon = v;
                  if (v) _text.clear();
                  if (v && _alert == 0) _alert = 1;
                }),
              )),
        ),
        const SizedBox(height: 16),
        NButton('Send flash', fill: N.red, icon: Icons.bolt_rounded, onTap: over ? null : _send),
        const SizedBox(height: 10),
        Center(child: Text('Costs one normal SMS. Some networks block data messages.', style: N.tx(11.5, color: N.muted))),
      ],
    );
  }
}
