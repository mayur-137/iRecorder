import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

/// iRecorder's own log (what it detected and did), to find problems without a PC.
class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  String _log = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await Native.call<String>('getLogs');
    if (mounted && r != _log) setState(() => _log = r ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final lines = _log.isEmpty ? <String>[] : _log.split('\n').reversed.toList();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 22, 6),
            child: Row(children: [
              IconButton(tooltip: 'Back', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded, color: N.fg)),
              Text('LOGS', style: N.dm(28)),
              const Spacer(),
              NIconButton(
                icon: Icons.copy_rounded,
                tooltip: 'Copy',
                size: 40,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: _log));
                  previewSnack(context, 'Logs copied');
                },
              ),
              const SizedBox(width: 8),
              NIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Clear',
                size: 40,
                onTap: () async {
                  await Native.call('clearLogs');
                  _load();
                },
              ),
            ]),
          ),
          Expanded(
            child: lines.isEmpty
                ? Center(child: Text('NOTHING LOGGED YET', style: N.mono()))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
                    itemCount: lines.length,
                    itemBuilder: (_, i) {
                      final l = lines[i];
                      final bad = RegExp(r'FAILED|failed|SILENCED|error|no .*permission', caseSensitive: false).hasMatch(l);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(l, style: N.mono(size: 11, color: bad ? N.red : N.soft, spacing: 0).copyWith(height: 1.35)),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
