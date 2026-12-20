import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/theme_palette.dart';
import '../../core/localization/app_translation.dart';
import '../../features/timer/focus_mode_notifier.dart';
import '../../features/settings/settings_notifier.dart';
import 'classic_top_tabs.dart';
import 'classic_zoom.dart';
import 'sidebar_nav.dart';

class AppShell extends ConsumerWidget {
  static const Key exitFocusButtonKey = ValueKey('app-shell-exit-focus');

  final Widget child;
  final String currentRoute;

  const AppShell({
    super.key,
    required this.child,
    required this.currentRoute,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focusState = ref.watch(focusModeProvider);
    final isFocusActive = focusState.isStrictFocus || focusState.isMiniPlayer;
    final classicZoom = ref.watch(settingsNotifierProvider.select((s) => s.classicYptLook));
    final topTabs = ref.watch(settingsNotifierProvider.select((s) => s.classicTopTabs));
    final t = ref.watch(appTranslationProvider);
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: [
          if (topTabs)
            Column(
              children: [
                if (!isFocusActive) ClassicTopTabs(currentRoute: currentRoute),
                Expanded(
                  child: classicZoom ? ClassicZoom(child: child) : child,
                ),
              ],
            )
          else
            Row(
              children: [
                if (!isFocusActive) ...[
                  SidebarNav(currentRoute: currentRoute),
                  Container(
                    width: 1,
                    color: palette.border,
                  ),
                ],
                Expanded(
                  child: classicZoom ? ClassicZoom(child: child) : child,
                ),
              ],
            ),

          // Floating Exit Focus Button when in Focus Mode.
          // Anchored at bottom-left so it never overlaps top headers (e.g.
          // TimerScreen's "Total Time Today" slot at top-left).
          if (isFocusActive)
            Positioned(
              key: AppShell.exitFocusButtonKey,
              bottom: 16,
              left: 16,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => ref.read(focusModeProvider.notifier).exitFocusModes(),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: palette.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.close_fullscreen_rounded, size: 16, color: palette.textSecondary),
                        const SizedBox(width: 8),
                        Text(
                          t.tr('exit_focus', fallback: 'Sair do Foco'),
                          style: TextStyle(color: palette.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
