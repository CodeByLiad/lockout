import 'package:flutter/material.dart';
import '../services/display_units.dart';

import '../services/database_service.dart';
import '../theme/lockout_colors.dart';
import '../widgets/house/nv_app_navigation.dart';
import '../widgets/pv/pv_buttons.dart';
import '../widgets/pv/pv_card.dart';
import '../widgets/pv/pv_nav_bar.dart';
import 'food_tab.dart';
import 'progress_tab.dart';
import 'routines_tab.dart';
import 'settings_screen.dart';
import 'settings_hub.dart';
import 'today_tab.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  String _selected = 'home';
  bool _foodEnabled = true;
  bool _loaded = false;
  bool _workoutActive = false;
  final _today = GlobalKey<TodayTabState>();
  final _training = GlobalKey<RoutinesTabState>();
  final _food = GlobalKey<FoodTabState>();
  final _progress = GlobalKey<ProgressTabState>();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  // The floating bar has a fixed footprint, so the undo banner's clearance is
  // that footprint plus the device's bottom safe area.
  void _reportNavHeight(Duration _) {
    if (!mounted) return;
    final height =
        PvNavBar.reservedHeight + MediaQuery.viewPaddingOf(context).bottom;
    if (NvAppNavigation.lastRenderedHeight.value != height) {
      NvAppNavigation.lastRenderedHeight.value = height;
    }
  }

  @override
  void dispose() {
    NvAppNavigation.lastRenderedHeight.value = 0.0;
    super.dispose();
  }

  Future<void> _loadSettings() async {
    await DisplayUnits.load();
    final enabled = await DatabaseService.instance.getSetting(
      'food_tab_enabled',
      defaultValue: 'true',
    );
    if (!mounted) return;
    setState(() {
      _foodEnabled = enabled == 'true';
      if (!_foodEnabled && _selected == 'food') _selected = 'home';
      _loaded = true;
    });
    _refresh();
  }

  void _refresh() {
    switch (_selected) {
      case 'home':
        _today.currentState?.reload();
      case 'workout':
        _training.currentState?.reload();
      case 'progress':
        _progress.currentState?.reload();
      case 'food':
        _food.currentState?.reload();
    }
  }

  void _go(String id, {ProgressSegment? segment}) {
    if (id == 'settings') {
      _openSettings();
      return;
    }
    if (id == 'reminders') {
      _openReminders();
      return;
    }
    if (id == 'food' && !_foodEnabled) return;
    setState(() => _selected = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
      if (id == 'progress' && segment != null) {
        _progress.currentState?.showSegment(segment);
      }
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsHub(
          onSettingsUpdated: _loadSettings,
          workoutActive: _workoutActive,
        ),
      ),
    );
    if (mounted) await _loadSettings();
  }

  Future<void> _openReminders() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsBody(
          onSettingsUpdated: _loadSettings,
          section: 'reminders',
          restoreAllowed: !_workoutActive,
        ),
      ),
    );
    if (mounted) await _loadSettings();
  }

  void _startToday() => _today.currentState?.startScheduledSession();

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    WidgetsBinding.instance.addPostFrameCallback(_reportNavHeight);
    final tabs = NvAppNavigation.visibleTabs(foodTabEnabled: _foodEnabled);
    final index = tabs.indexWhere((t) => t.id == _selected);
    final screens = <Widget>[
      TodayTab(
        key: _today,
        onNavigate: _go,
        onOpenSettings: _openSettings,
        foodTabEnabled: _foodEnabled,
        presentSessionAsRoute: true,
        onSessionChanged: (active) {
          if (mounted) setState(() => _workoutActive = active);
        },
      ),
      RoutinesTab(
        key: _training,
        onStartToday: _startToday,
        onStartDay: (day) => _today.currentState?.startDay(day),
        onOpenSettings: _openSettings,
      ),
      ProgressTab(key: _progress, onOpenSettings: _openSettings),
      if (_foodEnabled) FoodTab(key: _food, onOpenSettings: _openSettings),
    ];
    return PopScope(
      canPop: _selected == 'home' && !_workoutActive,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selected != 'home') {
          _go('home');
        } else if (_workoutActive) {
          _today.currentState?.resumeSession();
        }
      },
      child: Scaffold(
        backgroundColor: LockoutColors.of(context).canvas,
        body: Stack(
          children: [
            Positioned.fill(
              child: IndexedStack(
                index: index < 0 ? 0 : index,
                children: [
                  for (var i = 0; i < screens.length; i++)
                    TickerMode(enabled: i == index, child: screens[i]),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<bool>(
                valueListenable: SettingsBody.importInFlight,
                builder: (context, busy, _) => AbsorbPointer(
                  absorbing: busy,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_workoutActive) _resumeStrip(context),
                      PvNavBar(
                        tabs: tabs,
                        currentIndex: index < 0 ? 0 : index,
                        onTap: (i) => _go(tabs[i].id),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resumeStrip(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: PvCard(
        color: c.ink,
        radius: 24,
        padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
        child: Row(
          children: [
            Icon(Icons.fitness_center_rounded, color: c.card, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Workout in progress',
                style: text.titleSmall!.copyWith(color: c.card),
              ),
            ),
            PvPillButton(
              key: const ValueKey('resume-workout'),
              label: 'Resume',
              tone: PvPillTone.primary,
              height: 48,
              onPressed: () => _today.currentState?.resumeSession(),
            ),
          ],
        ),
      ),
    );
  }
}
