# Pending Changelog

Entries staged here are moved into `CHANGELOG.md` under `## [Unreleased]`
during development and into a numbered section when a release is cut (see the
release checklist in `CHANGELOG.md`). **This file is tracked in git.**

Add new entries below the appropriate heading.

## Added

- Theme Studio entry now warns it is a feature under development (28
  locales): every entry point (Criar and editing an installed theme) shows a
  dialog linking https://github.com/huneyoliv/desky/issues for bugs AND
  suggestions; Cancelar stays in the picker, Abrir mesmo assim proceeds.
- Theme Studio: palette editor covering all 18 schema color tokens, grouped
  (surfaces, borders, brand, text, heatmap), with a one-click reset to the
  base preset's palette. Custom themes could previously inherit only the exact
  colors of the preset they started from.
- Theme Studio: typography editor for all 8 text roles (app, title, body,
  button, navigation, field, number, timer) with font import (TTF/OTF), color,
  size, weight, letter spacing, line height, opacity, outline, shadow and glow.
  Previously only the timer role was reachable.
- Theme Studio: preview screen selector ("Tela da prévia") driving both the
  wallpaper editor and a per-screen preview specimen, making
  `spec.screenOverrides` and per-screen wallpapers authorable for all 12
  screens the shell resolves.
- Theme Studio: scope switch for the wallpaper ("Aplicar apenas nesta tela")
  moved to the top of the panel with a subtitle that states what is being
  edited (global vs. this screen only).
- Per-screen surfaces end-to-end: `ThemeSpec.surfaceFor` /
  `withSurfaceOverride` store per-screen overrides under
  `screenOverrides[screen][surfaceId]['surface']`; the Studio's surface
  editor gains the same scope switch as the wallpaper (editing a component
  with a preview screen selected can write that screen only); the preview
  specimens resolve surfaces per screen; and the real shell (sidebar +
  classic top tabs) now consumes the screen-scoped surface for the current
  route. Per-screen theming no longer stops at the wallpaper.
- Real screens now consume per-screen surfaces through the reusable
  `ScreenSurfaceBox`: the timer header (titleBar), the profile user card and
  the ranks analytics/heatmap/calendar cards fall back to the exact previous
  palette look when no surface is defined.
- More real screens consume per-screen surfaces: the group list cards
  (groups), avatar item cards (store), challenge cards (challenges), deck
  cards (flashcards), the Smartbook empty-state card and the login form
  fields (resolved `fields` surface fill). Store's equipped highlight rides
  on top via `foregroundDecoration`, so theming never hides state.
- Remaining shell surfaces themed: the notifications header (`topBar`) and
  cards (unread keeps a primary outline via `foregroundDecoration`), the
  planner side panel (`containers`, right-divider fallback via the new
  `fallbackBorder` parameter) and themed dialogs (groups private-join and
  planner D-Day use the app-wide `dialogs` surface via
  `dialogsSurfaceFillColor`).
- Fixed `ThemeSurface.copyWith` turning a null gradient into an empty list,
  which crashed painting (`colors.length >= 2`) for any themed surface
  without a gradient that passed through the copy (e.g. every
  `ScreenSurfaceBox` radius injection). Caught by the new box widget test.
- Per-screen typography end-to-end: `ThemeSpec.typographyFor` /
  `withTypographyOverride` (stored under
  `screenOverrides[screen]['typography'][role]`); the typography editor gains
  the scope switch; the preview specimens resolve typography per screen; and
  the timer digits consume the screen-scoped timer role.
- Theme Studio: Resources panel for imported fonts/images/videos with usage
  status, and shortcut entries for palette/typography/wallpaper/resources.
- Localization for ~143 Theme Studio strings: native copy in ALL 28 locales
  (pt + en complete from the start; es, fr, de, it, ru, ja, ko, zh variants,
  da, nb, sv, nl, pl, tr, id, vi, et, fi, hi, lt, lv, th reviewed in the
  second pass). Keys are present in all 28 locale files (parity enforced by
  the translations test).

## Fixed

- Theme Studio / Importar / custom-theme sections were dead code:
  `kCustomThemesEnabled` was hard-coded to `false`, hiding the whole custom
  theme pipeline behind a flag that could never be turned on. The flag and the
  legacy custom-theme editor dialog were removed; the picker now always lists
  installed custom themes with Criar/Importar/edit/export.
- `ThemeStudioController._withoutResource` dropped `paletteBrightness` and
  provenance metadata when removing a resource; it now rebuilds through
  `ThemeSpec.copyWith`.
- `ThemeSpec.copyWith` was dropping `basePresetId`, `palette`,
  `paletteBrightness`, `typography` and `wallpaper`; it is now full-field and
  validated helpers `withPaletteColor` / `withTypographyRole` were added.
- Reusing the app-wide `apply` translation key in the Studio top bar rendered
  the group-action text ("Definir para este Grupo") and overflowed the bar;
  the Studio now uses its own `studio_apply` key.

## Known Limitations

- Theme Studio strings are English (not yet natively reviewed) in da, et, fi,
  hi, id, lt, lv, nb, nl, pl, sv, th, tr, vi.
- Fonts: only TTF/OTF are accepted (no WOFF/WOFF2).
- Animated GIF wallpapers render essentially static in the Studio preview.
- Video wallpapers show a placeholder in the Studio preview; real playback
  only happens in the app shell.
- The preview body is a per-screen *specimen* (title, cards, fields), not the
  real screens; surface/typography/wallpaper decisions are representative but
  not pixel-identical to the live app.
- ~340 hard-coded `Color(...)`/`Colors.*` usages in 58 files outside
  `lib/core/theme` still ignore custom themes (worst offenders: timer_screen,
  group_leader_panel, profile_screen, ranks_screen).

## Changed

- Undo/redo semantics: each ungrouped mutation is its own undo step;
  consecutive mutations sharing a group coalesce into one step.
- The wallpaper scope switch copies the global wallpaper into the override on
  enable and removes only the override on disable; the global wallpaper is
  never rewritten by toggling scope.
