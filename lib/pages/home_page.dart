import 'dart:async';

import 'package:flutter/material.dart';

import '../app_model.dart';
import '../logo_mark.dart';
import '../theme.dart';
import '../widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // 1 s tick so the recording timer and the next-call countdown move.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _ring.dispose();
    super.dispose();
  }

  String _mmss(int ms) {
    final t = Duration(milliseconds: ms < 0 ? 0 : ms);
    return '${t.inMinutes.toString().padLeft(2, '0')}:${(t.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    if (!m.ready) return const Center(child: CircularProgressIndicator(color: N.fg, strokeWidth: 2));
    final rec = m.b('recording');
    if (rec) {
      if (!_ring.isAnimating) _ring.repeat();
    } else {
      _ring.stop();
    }
    return PageShell(
      header: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          const LogoMark(size: 30),
          const SizedBox(width: 10),
          Text('IRECORDER', style: N.mono(color: N.fg)),
          const Spacer(),
          if (rec) ...[const BlinkDot(size: 7), const SizedBox(width: 7), Text('REC', style: N.mono(color: N.red))]
          else ...[
            Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF3B3B3B))),
            const SizedBox(width: 7),
            Text('IDLE', style: N.mono()),
          ],
        ]),
      ),
      children: [
        rec ? _recording(context, m) : _watching(context, m),
        const SizedBox(height: 14),
        if (m.status['error'] != null) ...[_error(m), const SizedBox(height: 14)],
        if (!rec) ...[
          NCard(
            radius: 28,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(children: [
              Text('AUTO-RECORD CALLS', style: N.mono(color: N.fg)),
              const Spacer(),
              NSwitch(value: m.b('monitoring'), onChanged: (v) => m.call('setMonitoring', {'on': v})),
            ]),
          ),
          const SizedBox(height: 12),
          NButton('Record now', icon: Icons.fiber_manual_record_rounded, onTap: m.b('starting') ? null : () => m.call('toggleManual')),
        ] else ...[
          NButton('Stop and save', fill: N.red, icon: Icons.stop_rounded, onTap: () => m.call('toggleManual')),
          const SizedBox(height: 14),
          NGroup(rows: [
            NRow('Your voice', trailing: Text(m.status['error'] == null ? 'Recorded' : 'Check', style: N.tx(13))),
            NRow('Status bar dot', trailing: Text('Blinking', style: N.tx(13, color: N.red))),
          ]),
        ],
        const SizedBox(height: 14),
        if (!rec) _stats(context, m),
        const SizedBox(height: 14),
        _setup(context, m),
        const SizedBox(height: 22),
        Text(
          'Recordings are saved by Nothing Recorder: open it to listen. Recording calls may need the other person\'s consent where you live.',
          style: N.tx(11.5, color: N.muted, height: 1.4),
        ),
      ],
    );
  }

  Widget _watching(BuildContext context, AppModel m) {
    final monitoring = m.b('monitoring');
    final listening = m.b('listening');
    final starting = m.b('starting');
    String word;
    String sub;
    if (starting) {
      word = 'START\nING';
      sub = 'One moment...';
    } else if (!monitoring) {
      word = 'AUTO\nOFF';
      sub = 'Turn on Auto-record to record calls by themselves.';
    } else if (!listening) {
      word = 'NOT\nREADY';
      sub = 'Give notification access in Settings so calls can be detected.';
    } else {
      word = 'WATCH\nING';
      sub = 'Internet calls and SIM calls are recorded by themselves.';
    }
    return NCard(
      radius: 32,
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        height: 220,
        child: Stack(children: [
          const Positioned(right: -18, bottom: -18, child: DotGrid(width: 150, height: 110)),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: monitoring && listening ? N.red : N.dim)),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const NLabel('Status'),
            const SizedBox(height: 12),
            Text(word, style: N.dm(54, height: 1.02)),
            const SizedBox(height: 12),
            SizedBox(width: 230, child: Text(sub, style: N.tx(14, color: N.soft, height: 1.4))),
          ]),
        ]),
      ),
    );
  }

  Widget _recording(BuildContext context, AppModel m) {
    final started = (m.status['startedAt'] as num?)?.toInt() ?? 0;
    return NCard(
      radius: 32,
      border: N.red,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 26),
      child: Column(children: [
        Align(alignment: Alignment.centerLeft, child: NLabel('Recording', color: N.red)),
        SizedBox(
          height: 190,
          child: Center(
            child: AnimatedBuilder(
              animation: _ring,
              builder: (_, _) => Stack(alignment: Alignment.center, children: [
                for (final phase in [0.0, 0.5])
                  Builder(builder: (_) {
                    final t = (_ring.value + phase) % 1.0;
                    return Opacity(
                      opacity: (1 - t) * 0.8,
                      child: Container(
                        width: 80 + 110 * t,
                        height: 80 + 110 * t,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: N.red, width: 1.5)),
                      ),
                    );
                  }),
                Container(width: 64, height: 64, decoration: const BoxDecoration(shape: BoxShape.circle, color: N.red)),
              ]),
            ),
          ),
        ),
        Text(_mmss(DateTime.now().millisecondsSinceEpoch - started), style: N.dm(72)),
        const SizedBox(height: 10),
        Text('${m.status['app']}', style: N.tx(17, w: FontWeight.w500)),
        const SizedBox(height: 4),
        const NLabel('Both voices · Nothing Recorder'),
      ]),
    );
  }

  Widget _error(AppModel m) => NCard(
        radius: 22,
        border: N.red,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: N.red),
          const SizedBox(width: 10),
          Expanded(child: Text('${m.status['error']}', style: N.tx(12.5, color: N.fg, height: 1.35))),
        ]),
      );

  Widget _stats(BuildContext context, AppModel m) {
    final c = m.nextUp;
    return Row(children: [
      Expanded(
        child: NCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const NLabel('Recorded today'),
            const SizedBox(height: 8),
            Text('03', style: N.dm(44)),
          ]),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: NCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          onTap: () => m.tab.value = 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            NLabel(c == null ? 'Next call' : 'Next · ${c.title}'),
            const SizedBox(height: 8),
            Text(c == null ? '--:--' : _hhmm(c.at.difference(DateTime.now())), style: N.dm(34, height: 1.2)),
          ]),
        ),
      ),
    ]);
  }

  String _hhmm(Duration d) {
    if (d.isNegative) return '00:00';
    final h = d.inHours;
    if (h >= 100) return '${d.inDays}D';
    return '${h.toString().padLeft(2, '0')}:${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  }

  Widget _setup(BuildContext context, AppModel m) {
    final items = <(String, String, bool, String?)>[
      ('Nothing Recorder', m.b('nothingInstalled') ? 'Version ${m.status['nothingVersion']}' : 'Not found on this phone', m.b('nothingInstalled'), null),
      ('Notification access', 'Call detection', m.b('notifAccess'), 'openNotificationAccess'),
      ('Display over other apps', 'Red dot, and your own voice', m.b('overlayOk'), 'openOverlay'),
      ('Phone and call log', 'SIM calls and scheduled calls', m.b('phonePerm'), 'requestPermissions'),
      ('Notifications', 'Countdown and reminders', m.b('notifPerm'), 'requestPermissions'),
      ('Exact alarms', 'So a scheduled call fires on time', m.b('exactOk'), 'openExactAlarms'),
    ];
    final missing = items.where((e) => !e.$3).toList();
    if (missing.isEmpty) {
      return Row(children: [
        const Icon(Icons.check_rounded, size: 16, color: N.fg),
        const SizedBox(width: 10),
        Text('ALL SET · ${items.length} OF ${items.length}', style: N.mono()),
      ]);
    }
    return NGroup(rows: [
      for (final e in missing)
        NRow(e.$1, sub: e.$2, trailing: _fix(() => m.call(e.$4!))),
    ]);
  }

  Widget _fix(VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: N.red, borderRadius: BorderRadius.circular(18)),
          child: Text('FIX', style: N.tx(12, w: FontWeight.w700).copyWith(letterSpacing: 1)),
        ),
      );
}
