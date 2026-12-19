### Added

- **Per-screen theming end-to-end.** The Theme Studio can now scope wallpaper,
  surfaces and typography to a single screen, the live preview shows the
  scoped result, and the real app renders it — navigation, top tabs, the timer
  header, the main cards of profile/ranks/groups/store/challenges/flashcards/
  smartbook, the notifications header and cards, the planner side panel, the
  login fields and themed dialogs. Without a themed surface every one of those
  keeps the exact previous palette look.
- **Theme Studio completed.** Palette editor (all 18 schema color tokens,
  grouped, one-click reset to the base preset), typography editor for all 8
  text roles with font import (TTF/OTF), outline, shadow and glow, a
  per-screen preview selector with per-screen specimens, a Resources panel
  for imported fonts/images/videos, and undo/redo with grouped slider steps.
- **Timer sound effects are real.** The "Efeitos Sonoros do Cronômetro"
  toggle used to save a preference that nothing read — no code in the app
  ever played audio (issue #5). Starting, pausing and stopping a session and
  finishing a Pomodoro phase now play short bundled tones; the toggle is
  honoured on every call and a missing audio output can never crash the timer.
- **The Studio warns it is under development.** Every entry point shows a
  dialog in all 28 locales linking https://github.com/huneyoliv/desky/issues
  for bugs AND suggestions; Cancelar stays in the picker, Abrir mesmo assim
  proceeds.
- **~143 Theme Studio strings localized natively in all 28 locales**, with
  mechanical parity tests enforcing the key set.

### Fixed

- The desktop scrollbar thumb is now 10px (14px hovered/dragging) with a 48px
  minimum length, instead of the 8px framework default users reported as too
  narrow to grab with the mouse (issue #5).
- Theme Studio / Importar / custom-theme sections were dead code:
  `kCustomThemesEnabled` was hard-coded to `false`, hiding the whole
  custom-theme pipeline behind a flag that could never be turned on. The flag
  and the legacy dialog were removed; the picker always lists installed
  custom themes.
- `ThemeSpec.copyWith` dropped `basePresetId`, `palette`, `paletteBrightness`,
  `typography` and `wallpaper`; it is now full-field with validated
  `withPaletteColor` / `withTypographyRole` helpers.
- `ThemeStudioController._withoutResource` dropped `paletteBrightness` and
  provenance metadata when removing a resource.
- `ThemeSurface.copyWith` turned a null gradient into an empty list, which
  crashed painting for any themed surface without a gradient.
- Reusing the app-wide `apply` translation key in the Studio top bar rendered
  the group-action text and overflowed the bar.

### Known Limitations

- Fonts: only TTF/OTF are accepted (no WOFF/WOFF2).
- Animated GIF wallpapers render essentially static in the Studio preview;
  video wallpapers show a placeholder there (real playback happens in the app
  shell).
- The preview body is a per-screen specimen, not the real screens.
- ~340 hard-coded `Color(...)`/`Colors.*` usages outside `lib/core/theme`
  still ignore custom themes on some deep widgets.
- Sound enhancements requested in issue #5 (repeat-until-acknowledged task
  sound, multiple sound options) are planned follow-ups.
