import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final lines = _log.isEmpty ? <String>[] : _log.split('\n').reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
        actions: [
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _log));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Logs copied')));
            },
          ),
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await Native.call('clearLogs');
              _load();
            },
          ),
        ],
      ),
      body: lines.isEmpty
          ? Center(child: Text('Nothing logged yet.', style: TextStyle(color: scheme.onSurfaceVariant)))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: lines.length,
              itemBuilder: (_, i) {
                final l = lines[i];
                final bad = RegExp(r'FAILED|failed|SILENCED|error|no .*permission', caseSensitive: false).hasMatch(l);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    l,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      height: 1.3,
                      color: bad ? scheme.error : scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
    );
  }
}
