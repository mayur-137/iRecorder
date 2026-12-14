import 'package:flutter/material.dart';

import '../app_model.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'logs_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Widget _small(String label, VoidCallback onTap, {bool red = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: red ? N.red : null,
            border: red ? null : Border.all(color: N.fg),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(label.toUpperCase(), style: N.tx(12, w: FontWeight.w700).copyWith(letterSpacing: 1)),
        ),
      );

  Widget _ok() => Text('OK', style: N.mono(color: N.fg));

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final apps = (m.status['apps'] as List?)?.cast<Map>() ?? [];
    return PageShell(
      title: 'SETTINGS',
      children: [
        const Section('SIM calls'),
        NGroup(rows: [
          NRow('Record SIM calls',
              sub: 'Calls made or taken in Google Phone',
              trailing: NSwitch(value: m.b('simRecord'), onChanged: (v) => m.call('setBool', {'key': 'simRecord', 'on': v}))),
          if (m.b('simRecord')) ...[
            NRow('Incoming', trailing: NSwitch(value: m.b('simIn'), onChanged: (v) => m.call('setBool', {'key': 'simIn', 'on': v}))),
            NRow('Outgoing',
                sub: 'Recorded from dialing, ringing included',
                trailing: NSwitch(value: m.b('simOut'), onChanged: (v) => m.call('setBool', {'key': 'simOut', 'on': v}))),
          ],
        ]),
        const Section('Internet calls'),
        NGroup(rows: [
          for (final a in apps)
            NRow('${a['name']}', trailing: NSwitch(value: a['on'] == true, onChanged: (v) => m.call('setApp', {'pkg': a['pkg'], 'on': v}))),
          NRow('Other calling apps',
              sub: 'Any app that starts a call and is not listed',
              trailing: NSwitch(value: m.b('otherApps'), onChanged: (v) => m.call('setOtherApps', {'on': v}))),
        ]),
        const Section('Scheduled calls'),
        NGroup(rows: [
          NRow('Wait while in a pocket',
              sub: 'A self-dial waits until the phone is out',
              trailing: NSwitch(value: m.b('pocketWait'), onChanged: (v) => m.call('setBool', {'key': 'pocketWait', 'on': v}))),
          NRow('Skip if I just talked to them',
              sub: 'A scheduled call is dropped when you spoke to that person in the last 20 minutes',
              trailing: NSwitch(value: m.b('skipRecent'), onChanged: (v) => m.call('setBool', {'key': 'skipRecent', 'on': v}))),
          NRow('Auto-redial',
              sub: 'Call a scheduled call again when it is not answered',
              trailing: NSwitch(value: m.b('redialOn'), onChanged: (v) => m.call('setBool', {'key': 'redialOn', 'on': v}))),
          if (m.b('redialOn')) ...[
            NRow('Tries', trailing: Stepper3(value: m.pi('redialTries'), min: 1, max: 10, onChanged: (v) => m.call('setInt', {'key': 'redialTries', 'value': v}))),
            NRow('Gap between tries',
                trailing: Stepper3(value: m.pi('redialGap'), min: 5, max: 60, step: 5, suffix: 'S', onChanged: (v) => m.call('setInt', {'key': 'redialGap', 'value': v}))),
          ],
          if (m.sims.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Call all scheduled calls from', style: N.tx(15)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  NChip('Default', selected: m.commonSim == '', onTap: () async {
                    final n = await m.setSimForAll('');
                    if (context.mounted) previewSnack(context, '$n calls set to the default SIM');
                  }),
                  for (var i = 0; i < m.sims.length; i++)
                    NChip('SIM ${i + 1} · ${m.sims[i]['label']}', selected: m.commonSim == m.sims[i]['id'], onTap: () async {
                      final n = await m.setSimForAll(m.sims[i]['id']!);
                      if (context.mounted) previewSnack(context, '$n calls set to SIM ${i + 1}');
                    }),
                ]),
              ]),
            ),
          NRow('Import from iCaller',
              sub: 'Pick an iCaller backup file (Documents/iCaller/Backups)',
              trailing: _small('Import', () async {
                final n = await m.importBackup();
                if (context.mounted && n >= 0) previewSnack(context, n == 0 ? 'Nothing new to import' : 'Imported $n scheduled calls');
              })),
        ]),
        const Section('Receiving flash'),
        NGroup(rows: [
          NRow('Show flash messages', trailing: NSwitch(value: m.pb('flashPopups'), onChanged: (v) => m.setPref('flashPopups', v))),
          NRow('Only from my contacts', trailing: NSwitch(value: m.pb('flashContactsOnly'), onChanged: (v) => m.setPref('flashContactsOnly', v))),
          NRow('Allow loud ring',
              sub: 'Contacts only, rings even on silent',
              trailing: NSwitch(value: m.pb('flashLoudRing'), onChanged: (v) => m.setPref('flashLoudRing', v))),
        ]),
        const Section('Recording indicator'),
        NGroup(rows: [
          NRow('Blinking red dot',
              sub: 'At the right of the battery while recording',
              trailing: _small('Preview', () async {
                final ok = await Native.callBool('previewDot');
                if (!ok && context.mounted) previewSnack(context, 'Allow "Display over other apps" first');
              })),
        ]),
        const Section('Setup'),
        NGroup(rows: [
          NRow('Nothing Recorder',
              sub: m.b('nothingInstalled') ? 'Version ${m.status['nothingVersion']}' : 'Not found on this phone',
              trailing: m.b('nothingInstalled') ? _ok() : null),
          NRow('Notification access', sub: 'Call detection', trailing: m.b('notifAccess') ? _ok() : _small('Fix', () => m.call('openNotificationAccess'), red: true)),
          NRow('Display over other apps', sub: 'Red dot, and your own voice', trailing: m.b('overlayOk') ? _ok() : _small('Fix', () => m.call('openOverlay'), red: true)),
          NRow('Phone and call log', sub: 'SIM calls, placing scheduled calls, redial', trailing: m.b('phonePerm') ? _ok() : _small('Fix', () => m.call('requestPermissions'), red: true)),
          NRow('Notifications', sub: 'Countdown and reminders', trailing: m.b('notifPerm') ? _ok() : _small('Fix', () => m.call('requestPermissions'), red: true)),
          NRow('Exact alarms', sub: 'So a scheduled call fires on time', trailing: m.b('exactOk') ? _ok() : _small('Fix', () => m.call('openExactAlarms'), red: true)),
          NRow('Battery', sub: m.b('batteryOk') ? 'Unrestricted' : 'Optional: Unrestricted if calls are missed', trailing: m.b('batteryOk') ? _ok() : _small('Set', () => m.call('openBattery'))),
        ]),
        const Section('About'),
        NGroup(rows: [
          NRow('Logs', sub: 'What iRecorder detected and did', trailing: const Icon(Icons.chevron_right_rounded, color: N.muted), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LogsPage()))),
          NRow('iRecorder', sub: 'Calls are recorded by Nothing Recorder', trailing: Text('${m.status['version'] ?? ''}', style: N.mono())),
        ]),
      ],
    );
  }
}
