import 'package:flutter/material.dart';

import '../services/database_service.dart';
import '../services/display_units.dart';
import '../services/goal_service.dart';
import '../theme/lockout_colors.dart';
import '../theme/theme_controller.dart';
import '../widgets/pv/pv.dart';
import 'about_screen.dart';
import 'profile_setup_screen.dart';
import 'settings_screen.dart';

/// Settings, composed after `Settings.dc.html`: a back circle and title, the
/// profile card, the System / Light / Dark theme choice, and grouped rows into
/// each sub-screen.
class SettingsHub extends StatefulWidget {
  final VoidCallback onSettingsUpdated;
  final bool workoutActive;
  const SettingsHub({
    super.key,
    required this.onSettingsUpdated,
    this.workoutActive = false,
  });

  @override
  State<SettingsHub> createState() => _SettingsHubState();
}

class _SettingsHubState extends State<SettingsHub> {
  String _name = '';
  double? _weightKg;
  double? _targetKg;
  String _heightUnit = 'cm';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = DatabaseService.instance;
      final name = await db.getSetting('profile_name', defaultValue: '');
      final heightUnit = await db.getSetting('height_unit', defaultValue: 'cm');
      final snap = await GoalService.instance.snapshot();
      if (!mounted) return;
      setState(() {
        _name = name.trim();
        _weightKg = snap.currentWeightKg;
        _targetKg = snap.profile.targetWeightKg > 0
            ? snap.profile.targetWeightKg
            : null;
        _heightUnit = heightUnit == 'ft' ? 'ft' : 'cm';
      });
    } catch (_) {
      // The card falls back to "Your profile"; every row still works.
    }
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (pageContext) => ProfileSetupScreen(
          editing: true,
          onCompleted: () {
            widget.onSettingsUpdated();
            Navigator.of(pageContext).pop();
          },
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _open(String section) async {
    if (section == 'goals') return _openProfile();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsBody(
          onSettingsUpdated: widget.onSettingsUpdated,
          section: section,
          restoreAllowed: !widget.workoutActive,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _selectBrightness(LockoutBrightnessChoice choice) async {
    try {
      await ThemeController.instance.selectBrightness(choice);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not apply the theme.')),
        );
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Row(
              children: [
                PvIconCircle(
                  icon: Icons.arrow_back_rounded,
                  semanticLabel: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Settings', style: text.headlineSmall),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _ProfileCard(
              name: _name,
              weightKg: _weightKg,
              targetKg: _targetKg,
              onEdit: _openProfile,
            ),
            const SizedBox(height: 24),
            const PvSectionHeader(title: 'Theme'),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: ThemeController.instance,
              builder: (context, _) => PvSegmented<LockoutBrightnessChoice>(
                label: 'Theme',
                options: const [
                  (LockoutBrightnessChoice.system, 'System'),
                  (LockoutBrightnessChoice.light, 'Light'),
                  (LockoutBrightnessChoice.dark, 'Dark'),
                ],
                selected: ThemeController.instance.brightnessChoice,
                onChanged: _selectBrightness,
              ),
            ),
            const SizedBox(height: 24),
            PvCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _Row(
                    icon: Icons.person_outline_rounded,
                    tone: PvTileTone.lilac,
                    title: 'Profile & goals',
                    onTap: () => _open('goals'),
                  ),
                  _Row(
                    icon: Icons.restaurant_outlined,
                    tone: PvTileTone.peach,
                    title: 'Nutrition targets',
                    onTap: () => _open('nutrition'),
                  ),
                  _Row(
                    icon: Icons.fitness_center_rounded,
                    tone: PvTileTone.blue,
                    title: 'Training preferences',
                    onTap: () => _open('training'),
                  ),
                  _Row(
                    icon: Icons.notifications_outlined,
                    tone: PvTileTone.yellow,
                    title: 'Reminders',
                    onTap: () => _open('reminders'),
                  ),
                  ValueListenableBuilder<String>(
                    valueListenable: DisplayUnits.weightUnit,
                    builder: (context, unit, _) => _Row(
                      icon: Icons.straighten_rounded,
                      tone: PvTileTone.lilac,
                      title: 'Units',
                      trailing: '$unit · $_heightUnit',
                      onTap: () => _open('units'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PvCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _Row(
                    icon: Icons.save_alt_rounded,
                    tone: PvTileTone.blue,
                    title: 'Backup & restore',
                    onTap: () => _open('data'),
                  ),
                  _Row(
                    icon: Icons.info_outline_rounded,
                    tone: PvTileTone.yellow,
                    title: 'About & credits',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AboutScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'Offline. No account needed.',
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.weightKg,
    required this.targetKg,
    required this.onEdit,
  });

  final String name;
  final double? weightKg;
  final double? targetKg;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final parts = <String>[
      if (weightKg != null) DisplayUnits.format(context, weightKg!),
      if (targetKg != null) 'goal ${DisplayUnits.format(context, targetKg!)}',
    ];
    return PvCard(
      color: c.primary,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            const Positioned.fill(
              child: PvSunsetGlow(
                size: Size(220, 160),
                alignment: Alignment.bottomRight,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.onPrimary,
                      shape: BoxShape.circle,
                    ),
                    child: name.isEmpty
                        ? Icon(Icons.person_rounded, color: c.primary)
                        : Text(
                            name.characters.first.toUpperCase(),
                            style: text.titleLarge?.copyWith(color: c.primary),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Your profile' : name,
                          style: text.titleLarge?.copyWith(color: c.onPrimary),
                        ),
                        if (parts.isNotEmpty)
                          Text(
                            parts.join(' · '),
                            style: text.bodyMedium?.copyWith(
                              color: c.onPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PvPillButton(
                    label: 'Edit',
                    tone: PvPillTone.soft,
                    height: 48,
                    onPressed: onEdit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A settings row: tinted icon tile, title, optional trailing value, chevron.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.tone,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final PvTileTone tone;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final fill = switch (tone) {
      PvTileTone.yellow => c.tileYellow,
      PvTileTone.peach => c.tilePeach,
      PvTileTone.blue => c.tileBlue,
      PvTileTone.lilac => c.tileLilac,
    };
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 20, color: c.onTile),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: text.titleSmall)),
                if (trailing != null) ...[
                  Text(trailing!, style: text.bodySmall),
                  const SizedBox(width: 6),
                ],
                Icon(Icons.chevron_right_rounded, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
