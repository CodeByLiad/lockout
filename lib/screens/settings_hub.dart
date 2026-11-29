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
    // Settings.dc.html: 24/20 page padding, 16dp between blocks.
    const gap = SizedBox(height: 16);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            24,
            20,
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
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Settings',
                      style: text.headlineSmall?.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.52,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            gap,
            SettingsProfileCard(
              name: _name,
              weightKg: _weightKg,
              targetKg: _targetKg,
              onEdit: _openProfile,
            ),
            gap,
            Text(
              'Theme',
              style: text.labelMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: c.muted,
              ),
            ),
            const SizedBox(height: 8),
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
            gap,
            _Group(
              rows: [
                _Row(
                  icon: Icons.person_outline_rounded,
                  fill: c.tileBlue,
                  tint: c.primary,
                  title: 'Profile & goals',
                  onTap: () => _open('goals'),
                ),
                _Row(
                  icon: Icons.local_fire_department_rounded,
                  fill: c.tileYellow,
                  tint: c.onTile,
                  title: 'Nutrition targets',
                  onTap: () => _open('nutrition'),
                ),
                _Row(
                  icon: Icons.fitness_center_rounded,
                  fill: c.tileLilac,
                  tint: c.onTile,
                  title: 'Training preferences',
                  onTap: () => _open('training'),
                ),
                _Row(
                  icon: Icons.notifications_none_rounded,
                  fill: c.tilePeach,
                  tint: c.warm,
                  title: 'Reminders',
                  onTap: () => _open('reminders'),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: DisplayUnits.weightUnit,
                  builder: (context, unit, _) => _Row(
                    icon: Icons.notes_rounded,
                    fill: c.track,
                    tint: c.ink,
                    title: 'Units',
                    trailing: '$unit · $_heightUnit',
                    onTap: () => _open('units'),
                  ),
                ),
              ],
            ),
            gap,
            _Group(
              rows: [
                _Row(
                  icon: Icons.download_rounded,
                  fill: c.tileBlue,
                  tint: c.primary,
                  title: 'Backup & restore',
                  onTap: () => _open('data'),
                ),
                _Row(
                  icon: Icons.info_outline_rounded,
                  fill: c.track,
                  tint: c.ink,
                  title: 'About & credits',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AboutScreen(),
                    ),
                  ),
                ),
              ],
            ),
            gap,
            Text(
              'Offline. No account needed.',
              style: text.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.muted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// The primary profile card (Settings.dc.html): radius 28, 18dp padding, a
/// soft orange glow bleeding off the bottom-right corner, a 56dp white avatar
/// with the initial, name 19 w800, details 13 w500, and a translucent Edit
/// pill. Shared with [SettingsBody].
class SettingsProfileCard extends StatelessWidget {
  const SettingsProfileCard({
    super.key,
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
      if (targetKg != null && targetKg! > 0)
        'goal ${DisplayUnits.format(context, targetKg!)}',
    ];
    // radial-gradient(circle, #FF8A4C, transparent 68%) on a 200dp circle
    // at right:-60 bottom:-90. The farthest-corner radius is .707 of the
    // side. The fade ends in transparent orange because CSS interpolates
    // premultiplied colours.
    final glowCore = Color.lerp(c.glowStart, c.glowMid, .6)!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: c.primary,
        child: Stack(
          children: [
            Positioned(
              right: -60,
              bottom: -90,
              width: 200,
              height: 200,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        radius: .707,
                        colors: [glowCore, glowCore.withValues(alpha: 0)],
                        stops: const [0, .68],
                      ),
                    ),
                  ),
                ),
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
                        ? Icon(Icons.person_rounded, size: 26, color: c.primary)
                        : Text(
                            name.characters.first.toUpperCase(),
                            style: text.titleLarge?.copyWith(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0,
                              color: c.primary,
                            ),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Your profile' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                            color: c.onPrimary,
                          ),
                        ),
                        if (parts.isNotEmpty)
                          Text(
                            parts.join(' · '),
                            style: text.bodyMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.onPrimary.withValues(alpha: .92),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  _EditPill(onPressed: onEdit),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 36dp translucent white pill with a white 13 w700 label; 48dp tap target.
class _EditPill extends StatelessWidget {
  const _EditPill({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      label: 'Edit',
      excludeSemantics: true,
      child: PvPressScale(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            height: 48,
            child: Center(
              widthFactor: 1,
              child: Material(
                color: c.onPrimary.withValues(alpha: .2),
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  customBorder: const StadiumBorder(),
                  child: SizedBox(
                    height: 36,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          'Edit',
                          style: text.labelLarge?.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: c.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A white group card, radius 24, 4dp vertical padding, 1dp hairlines
/// between rows.
class _Group extends StatelessWidget {
  const _Group({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return PvCard(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.track),
            rows[i],
          ],
        ],
      ),
    );
  }
}

/// A settings row: 38dp tinted icon tile (radius 13), 15 w700 title,
/// optional trailing value, chevron.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.fill,
    required this.tint,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color fill;
  final Color tint;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 18, color: tint),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: text.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
              ),
              if (trailing != null) ...[
                Text(
                  trailing!,
                  style: text.bodySmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}
