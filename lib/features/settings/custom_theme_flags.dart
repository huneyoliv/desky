/// Master switch for the custom-theme options (Theme Studio, import, editing
/// and the installed-themes list in the theme picker).
///
/// Disabled since the 1.2.2 stabilization release: the underlying code, store
/// and signed `.dky` pipeline stay in place and covered by tests, but the
/// options are hidden from the theme picker until the feature is re-enabled.
const bool kCustomThemesEnabled = false;
