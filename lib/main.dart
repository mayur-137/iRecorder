import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_model.dart';
import 'pages/flash_page.dart';
import 'pages/home_page.dart';
import 'pages/schedule_page.dart';
import 'pages/settings_page.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: N.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const IRecorderApp());
}

class IRecorderApp extends StatelessWidget {
  const IRecorderApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'iRecorder',
        debugShowCheckedModeBanner: false,
        theme: N.theme(),
        darkTheme: N.theme(),
        themeMode: ThemeMode.dark,
        home: const AppShell(),
      );
}

/// Bottom navigation with the four tabs.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final AppModel model = AppModel();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    model.startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    model.dispose();
    super.dispose();
  }

  // Recorder status is only polled while the app is on screen, so it costs nothing in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      model.startPolling();
    } else {
      model.stopPolling();
    }
  }

  static const _pages = <Widget>[HomePage(), SchedulePage(), FlashPage(), SettingsPage()];

  @override
  Widget build(BuildContext context) => AppScope(
        model: model,
        child: ValueListenableBuilder<int>(
          valueListenable: model.tab,
          builder: (context, index, _) => Scaffold(
            body: IndexedStack(index: index, children: _pages),
            bottomNavigationBar: _NavBar(index: index, onTap: (i) => model.tab.value = i),
          ),
        ),
      );
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;

  const _NavBar({required this.index, required this.onTap});

  static const _items = [
    ('Home', Icons.graphic_eq_rounded),
    ('Schedule', Icons.calendar_today_outlined),
    ('Flash', Icons.bolt_outlined),
    ('Settings', Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(color: N.bg, border: Border(top: BorderSide(color: N.line2))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 72,
            child: Row(children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: _items[i].$1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: i == index ? N.red : Colors.transparent),
                        ),
                        Icon(_items[i].$2, size: 23, color: i == index ? N.fg : N.dim),
                        const SizedBox(height: 5),
                        Text(_items[i].$1.toUpperCase(), style: N.mono(size: 10, color: i == index ? N.fg : N.dim, spacing: 1.2)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}
