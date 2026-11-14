import 'dart:async';

import 'package:flutter/material.dart';

import 'logo_mark.dart';
import 'logs_page.dart';
import 'native.dart';

const _watchGreen = Color(0xFF2EA66A);

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  Map<String, dynamic> s = {};
  Timer? _poll;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  bool _b(String k) => s[k] == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _pulse.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Status is only polled while the app is on screen, so it costs nothing in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
    } else {
      _poll?.cancel();
      _poll = null;
      _pulse.stop();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  Future<void> _refresh() async {
    final r = await Native.status();
    if (r == null || !mounted) return;
    setState(() => s = r);
    if (_b('recording')) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  Future<void> _call(String m, [Map<String, dynamic>? a]) async {
    await Native.call(m, a);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (s.isEmpty) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          LogoMark(size: 34),
          SizedBox(width: 12),
          Text('iRecorder'),
        ]),
        actions: [
          IconButton(
            tooltip: 'Logs',
            icon: const Icon(Icons.receipt_long_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LogsPage())),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _hero(context),
          const SizedBox(height: 14),
          _setup(context),
          const SizedBox(height: 14),
          _apps(context),
          const SizedBox(height: 14),
          _indicator(context),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Recordings are saved by Nothing Recorder: open it to listen. '
              'SIM calls are recorded by iCaller. Recording calls may need the other person\'s consent where you live.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- hero

  String _mmss(int ms) {
    final t = Duration(milliseconds: ms < 0 ? 0 : ms);
    final m = t.inMinutes.toString().padLeft(2, '0');
    final sec = (t.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  Widget _hero(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final rec = _b('recording');
    final starting = _b('starting');
    final monitoring = _b('monitoring');
    final listening = _b('listening');
    final active = rec || (monitoring && listening);

    // Red only means "recording now"; watching is calm green; off / not ready is neutral.
    final Color bg = rec
        ? cs.errorContainer
        : active
            ? Color.alphaBlend(_watchGreen.withValues(alpha: 0.22), cs.surfaceContainerHigh)
            : cs.surfaceContainerHigh;
    final Color fg = rec ? cs.onErrorContainer : cs.onSurface;

    String title;
    String sub;
    if (starting) {
      title = 'Starting recorder';
      sub = 'One moment...';
    } else if (rec) {
      title = 'Recording';
      final started = (s['startedAt'] as num?)?.toInt() ?? 0;
      sub = '${s['app']} · ${_mmss(DateTime.now().millisecondsSinceEpoch - started)}';
    } else if (!monitoring) {
      title = 'Auto-record is off';
      sub = 'Turn it on to record calls by themselves.';
    } else if (!listening) {
      title = 'Not listening yet';
      sub = 'Give notification access below so calls can be detected.';
    } else {
      title = 'Watching for calls';
      sub = 'WhatsApp, Meet, Zoom and Instagram calls are recorded automatically.';
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Orb(recording: rec, active: active, pulse: _pulse),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: fg)),
              const SizedBox(height: 2),
              Text(sub, style: tt.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.8))),
            ]),
          ),
        ]),
        if (s['error'] != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: cs.error),
              const SizedBox(width: 8),
              Expanded(child: Text('${s['error']}', style: tt.bodySmall?.copyWith(color: cs.error))),
            ]),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          style: rec ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
          onPressed: starting ? null : () => _call('toggleManual'),
          icon: Icon(rec ? Icons.stop_rounded : Icons.fiber_manual_record_rounded),
          label: Text(rec ? 'Stop and save' : 'Record now'),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Auto-record calls', style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
          value: monitoring,
          onChanged: (v) => _call('setMonitoring', {'on': v}),
        ),
      ]),
    );
  }

  // --------------------------------------------------------------- setup

  Widget _setup(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final required = <_Step>[
      _Step(Icons.mic_external_on_rounded, 'Nothing Recorder',
          _b('nothingInstalled') ? 'Version ${s['nothingVersion']}' : 'Not found on this phone', _b('nothingInstalled'), null),
      _Step(Icons.notifications_active_rounded, 'Call detection', 'Notification access', _b('notifAccess'),
          () => _call('openNotificationAccess')),
      _Step(Icons.fiber_manual_record_rounded, 'Recording dot',
          'Display over other apps. Also needed to record your own voice', _b('overlayOk'), () => _call('openOverlay')),
      _Step(Icons.phone_disabled_rounded, 'Skip SIM calls', 'Phone permission (iCaller records SIM calls)', _b('phonePerm'),
          () => _call('requestPermissions')),
    ];
    final battery = _Step(Icons.battery_charging_full_rounded, 'Battery',
        _b('batteryOk') ? 'Unrestricted' : 'Optional: set to Unrestricted if calls are ever missed', _b('batteryOk'),
        () => _call('openBattery'));
    final done = required.where((e) => e.ok).length;
    final allOk = done == required.length;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey(allOk),
          initiallyExpanded: !allOk,
          tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          leading: Icon(allOk ? Icons.verified_rounded : Icons.tune_rounded, color: allOk ? Colors.green : cs.primary),
          title: Text(allOk ? 'All set' : 'Setup', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('$done of ${required.length} done'),
          children: [for (final e in required) _stepRow(context, e), _stepRow(context, battery)],
        ),
      ),
    );
  }

  Widget _stepRow(BuildContext context, _Step e) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(e.ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: e.ok ? Colors.green : cs.outline),
      title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(e.sub, style: TextStyle(color: cs.onSurfaceVariant)),
      trailing: e.ok || e.fix == null
          ? null
          : FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 18)),
              onPressed: e.fix,
              child: const Text('Fix'),
            ),
    );
  }

  // ---------------------------------------------------------------- apps

  IconData _appIcon(String pkg) => switch (pkg) {
        'com.whatsapp' => Icons.chat_rounded,
        'com.whatsapp.w4b' => Icons.storefront_rounded,
        'com.google.android.apps.tachyon' || 'com.google.android.apps.meetings' => Icons.videocam_rounded,
        'us.zoom.videomeetings' => Icons.video_call_rounded,
        'com.instagram.android' => Icons.camera_alt_rounded,
        _ => Icons.call_rounded,
      };

  Widget _apps(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final apps = (s['apps'] as List?)?.cast<Map>() ?? [];
    Widget avatar(IconData i) => CircleAvatar(
          radius: 20,
          backgroundColor: cs.secondaryContainer,
          child: Icon(i, size: 20, color: cs.onSecondaryContainer),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Record calls from', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ),
          for (final a in apps)
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              secondary: avatar(_appIcon('${a['pkg']}')),
              title: Text('${a['name']}'),
              value: a['on'] == true,
              onChanged: (v) => _call('setApp', {'pkg': a['pkg'], 'on': v}),
            ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            secondary: avatar(Icons.apps_rounded),
            title: const Text('Other calling apps'),
            subtitle: const Text('Any app that starts a call and is not listed'),
            value: _b('otherApps'),
            onChanged: (v) => _call('setOtherApps', {'on': v}),
          ),
        ]),
      ),
    );
  }

  // ----------------------------------------------------------- indicator

  Widget _indicator(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Icon(Icons.fiber_manual_record_rounded, color: cs.error),
        title: const Text('Recording indicator', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: const Text('A blinking red dot at the right of the battery while a call is recorded'),
        trailing: FilledButton.tonal(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 18)),
          onPressed: () async {
            final ok = await Native.call<bool>('previewDot');
            if (ok != true && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Allow "Display over other apps" first')),
              );
            }
          },
          child: const Text('Preview'),
        ),
      ),
    );
  }
}

class _Step {
  final IconData icon;
  final String title;
  final String sub;
  final bool ok;
  final VoidCallback? fix;

  const _Step(this.icon, this.title, this.sub, this.ok, this.fix);
}

/// Round status icon; two rings expand from it while a call is being recorded.
class _Orb extends StatelessWidget {
  final bool recording;
  final bool active;
  final Animation<double> pulse;

  const _Orb({required this.recording, required this.active, required this.pulse});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color fill = recording ? cs.error : (active ? _watchGreen : cs.outlineVariant);
    final Color icon = recording ? cs.onError : (active ? Colors.white : cs.onSurfaceVariant);
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(alignment: Alignment.center, children: [
        if (recording)
          for (final phase in [0.0, 0.5])
            AnimatedBuilder(
              animation: pulse,
              builder: (_, _) {
                final t = (pulse.value + phase) % 1.0;
                return Opacity(
                  opacity: (1 - t) * 0.45,
                  child: Container(
                    width: 46 + 22 * t,
                    height: 46 + 22 * t,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: cs.error),
                  ),
                );
              },
            ),
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
          child: Icon(recording ? Icons.mic_rounded : (active ? Icons.hearing_rounded : Icons.mic_off_rounded),
              color: icon, size: 24),
        ),
      ]),
    );
  }
}
