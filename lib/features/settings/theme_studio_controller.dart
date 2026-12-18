import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme_spec.dart';

/// Selection ids used by the Theme Studio editor.
typedef StudioSelection = String;
typedef StudioResources = Map<String, Uint8List>;

/// An immutable editing snapshot. Resource maps are treated as immutable and
/// byte arrays are copied when they enter the controller.
class ThemeStudioSnapshot {
  const ThemeStudioSnapshot({required this.spec, required this.resources});

  final ThemeSpec spec;
  final StudioResources resources;

  /// Compatibility alias for the original controller API.
  ThemeSpec get draft => spec;
}

class ThemeStudioState {
  const ThemeStudioState({
    required this.spec,
    required this.resources,
    required this.selection,
    required this.dirty,
    required this.canUndo,
    required this.canRedo,
    required this.busy,
    required this.revision,
  });

  final ThemeSpec spec;
  final StudioResources resources;
  final StudioSelection? selection;
  final bool dirty;
  final bool canUndo;
  final bool canRedo;

  /// True while a file/store operation owns the editor. Mutations are still
  /// accepted by the controller so a stale asynchronous completion can be
  /// detected through [revision].
  final bool busy;

  /// Monotonically increases for every draft/resource change, including
  /// undo and redo. Selection and busy changes do not affect it.
  final int revision;

  ThemeSpec get draft => spec;
  bool get isBusy => busy;

  ThemeStudioState copyWith({
    ThemeSpec? spec,
    StudioResources? resources,
    StudioSelection? selection,
    bool clearSelection = false,
    bool? dirty,
    bool? canUndo,
    bool? canRedo,
    bool? busy,
    int? revision,
  }) {
    return ThemeStudioState(
      spec: spec ?? this.spec,
      resources: resources ?? this.resources,
      selection: clearSelection ? null : (selection ?? this.selection),
      dirty: dirty ?? this.dirty,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      busy: busy ?? this.busy,
      revision: revision ?? this.revision,
    );
  }
}

/// Holds the theme and all imported bytes under edition, isolated from the
/// active theme. Undo/redo snapshots contain BOTH the spec and its resources.
class ThemeStudioController extends StateNotifier<ThemeStudioState> {
  ThemeStudioController({
    required ThemeSpec initial,
    Map<String, List<int>> initialResources = const <String, List<int>>{},
  })  : _current = ThemeStudioSnapshot(
          spec: initial,
          resources: _copyResources(initialResources),
        ),
        _undo = <ThemeStudioSnapshot>[],
        _redo = <ThemeStudioSnapshot>[],
        super(ThemeStudioState(
          spec: initial,
          resources: _copyResources(initialResources),
          selection: null,
          dirty: false,
          canUndo: false,
          canRedo: false,
          busy: false,
          revision: 0,
        )) {
    // Use one snapshot instance as the saved/dirty identity marker.
    _current = ThemeStudioSnapshot(spec: initial, resources: state.resources);
    _saved = _current;
  }

  late ThemeStudioSnapshot _current;
  late ThemeStudioSnapshot _saved;
  final List<ThemeStudioSnapshot> _undo;
  final List<ThemeStudioSnapshot> _redo;
  String? _lastGroup;

  static StudioResources _copyResources(Map<String, List<int>> resources) {
    return Map<String, Uint8List>.unmodifiable(<String, Uint8List>{
      for (final entry in resources.entries)
        entry.key: Uint8List.fromList(entry.value),
    });
  }

  ThemeSpec get draft => state.spec;
  ThemeSpec get spec => state.spec;
  StudioResources get resources => state.resources;
  int get revision => state.revision;

  /// Public read-only view of the state (StateNotifier.state is protected
  /// outside the class); the screen listens to this notifier directly.
  ThemeStudioState get view => state;

  void select(StudioSelection? componentId) {
    _lastGroup = null;
    state = state.copyWith(
      selection: componentId,
      clearSelection: componentId == null,
    );
  }

  /// Starts a continuous gesture. The first change always creates a new
  /// history entry; subsequent changes with [group] coalesce until [endGroup].
  void beginGroup(String group) {
    _lastGroup = null;
  }

  void endGroup() {
    _lastGroup = null;
  }

  /// Applies [mutate] to the draft, recording one history entry. Prefer
  /// [beginGroup]/[endGroup] around slider gestures. Calling [mutate] directly
  /// with the same group remains supported for non-widget clients.
  void mutate(ThemeSpec Function(ThemeSpec spec) mutate, {String? group}) {
    _commit(
        spec: mutate(_current.spec),
        resources: _current.resources,
        group: group);
  }

  /// Atomically replaces the spec and/or the complete resource map.
  /// Prefer [putResource] for imports so unchanged byte arrays are reused.
  void commit({
    ThemeSpec? spec,
    Map<String, List<int>>? resources,
    String? group,
  }) {
    _commit(
      spec: spec ?? _current.spec,
      resources:
          resources == null ? _current.resources : _copyResources(resources),
      group: group,
    );
  }

  /// Adds/replaces one resource and optionally updates the spec in the same
  /// undo step (for example, importing an image and referencing it).
  void putResource(
    String assetId,
    List<int> bytes, {
    ThemeSpec Function(ThemeSpec spec)? updateSpec,
    String? group,
  }) {
    if (assetId.trim().isEmpty) {
      throw ArgumentError.value(assetId, 'assetId', 'Must not be empty.');
    }
    final nextResources = Map<String, Uint8List>.unmodifiable(
      <String, Uint8List>{
        ..._current.resources,
        assetId: Uint8List.fromList(bytes),
      },
    );
    _commit(
      spec: updateSpec?.call(_current.spec) ?? _current.spec,
      resources: nextResources,
      group: group,
    );
  }

  /// Removes bytes and every global/per-screen wallpaper or typography
  /// reference to [assetId]. Undo restores both references and bytes.
  void removeResource(String assetId) {
    final hadResource = _current.resources.containsKey(assetId);
    final nextSpec = _withoutResource(_current.spec, assetId);
    if (!hadResource && identical(nextSpec, _current.spec)) return;
    final nextResources = Map<String, Uint8List>.unmodifiable(
      <String, Uint8List>{
        for (final entry in _current.resources.entries)
          if (entry.key != assetId) entry.key: entry.value,
      },
    );
    _commit(spec: nextSpec, resources: nextResources);
  }

  void _commit({
    required ThemeSpec spec,
    required StudioResources resources,
    String? group,
  }) {
    final previous = _current;
    if (identical(spec, previous.spec) &&
        identical(resources, previous.resources)) {
      return;
    }
    final coalesce = group != null && group == _lastGroup && _undo.isNotEmpty;
    if (!coalesce) {
      _undo.add(previous);
      if (_undo.length > 100) _undo.removeAt(0);
    }
    _lastGroup = group;
    _redo.clear();
    _current = ThemeStudioSnapshot(spec: spec, resources: resources);
    _publishCurrent();
  }

  void _publishCurrent() {
    state = state.copyWith(
      spec: _current.spec,
      resources: _current.resources,
      dirty: !identical(_current, _saved),
      canUndo: _undo.isNotEmpty,
      canRedo: _redo.isNotEmpty,
      revision: state.revision + 1,
    );
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_current);
    _current = _undo.removeLast();
    _lastGroup = null;
    _publishCurrent();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_current);
    _current = _redo.removeLast();
    _lastGroup = null;
    _publishCurrent();
  }

  /// Restores the draft back to [base], keeping one history entry.
  void restore(
    ThemeSpec base, {
    Map<String, List<int>>? resources,
  }) {
    commit(spec: base, resources: resources);
  }

  bool isCurrentRevision(int expected) => state.revision == expected;

  /// Marks only the expected revision as saved. A completion belonging to an
  /// older asynchronous operation returns false and leaves newer edits dirty.
  bool markSaved({int? expectedRevision}) {
    if (expectedRevision != null && state.revision != expectedRevision) {
      return false;
    }
    _undo.clear();
    _redo.clear();
    _lastGroup = null;
    _saved = _current;
    state = state.copyWith(dirty: false, canUndo: false, canRedo: false);
    return true;
  }

  /// Runs one asynchronous editor operation at a time. The callback receives
  /// the exact spec/resources revision captured when the operation started.
  /// Returns false when another operation is already running.
  Future<bool> runExclusive(
    Future<void> Function(ThemeStudioSnapshot snapshot) operation,
  ) async {
    if (state.busy) return false;
    final snapshot = _current;
    state = state.copyWith(busy: true);
    try {
      await operation(snapshot);
      return true;
    } finally {
      if (mounted) state = state.copyWith(busy: false);
    }
  }
}

bool _wallpaperUsesResource(ThemeWallpaper wallpaper, String assetId) {
  return wallpaper.assetId == assetId ||
      wallpaper.perScreen.values
          .any((child) => _wallpaperUsesResource(child, assetId));
}

/// Whether any part of [spec] references [assetId].
bool studioSpecUsesResource(ThemeSpec spec, String assetId) {
  return _wallpaperUsesResource(spec.wallpaper, assetId) ||
      spec.typography.values.any((style) => style.fontAssetId == assetId);
}

ThemeSpec _withoutResource(ThemeSpec spec, String assetId) {
  if (!studioSpecUsesResource(spec, assetId)) return spec;
  final fallbackColor = spec.palette['background'] ?? '#000000';
  var typography = spec.typography;
  for (final role in spec.typography.keys.toList(growable: false)) {
    final style = spec.typography[role]!;
    if (style.fontAssetId != assetId) continue;
    // Rebuild the map lazily so untouched roles keep their instances.
    typography = Map<TypographyRole, TextStyleSpec>.of(typography);
    typography[role] = TextStyleSpec(
      weight: style.weight,
      size: style.size,
      letterSpacing: style.letterSpacing,
      height: style.height,
      color: style.color,
      opacity: style.opacity,
      outline: style.outline,
      shadow: style.shadow,
      glow: style.glow,
    );
  }
  // copyWith, not a hand-built ThemeSpec: a manual rebuild silently reset
  // paletteBrightness and sourceSchemaVersion, so removing a font dropped the
  // palette brightness the Studio had just edited.
  return spec.copyWith(
    typography: typography,
    wallpaper: _wallpaperWithoutResource(
      spec.wallpaper,
      assetId,
      fallbackColor,
    ),
  );
}

ThemeWallpaper _wallpaperWithoutResource(
  ThemeWallpaper wallpaper,
  String assetId,
  String fallbackColor,
) {
  final perScreen = <String, ThemeWallpaper>{};
  var childChanged = false;
  for (final entry in wallpaper.perScreen.entries) {
    final next = _wallpaperWithoutResource(
      entry.value,
      assetId,
      fallbackColor,
    );
    perScreen[entry.key] = next;
    childChanged = childChanged || !identical(next, entry.value);
  }
  final clearsReference = wallpaper.assetId == assetId;
  if (!clearsReference && !childChanged) return wallpaper;
  return ThemeWallpaper(
    kind: clearsReference ? 'color' : wallpaper.kind,
    color: clearsReference ? fallbackColor : wallpaper.color,
    assetId: clearsReference ? null : wallpaper.assetId,
    fit: wallpaper.fit,
    scale: wallpaper.scale,
    offsetX: wallpaper.offsetX,
    offsetY: wallpaper.offsetY,
    opacity: wallpaper.opacity,
    brightness: wallpaper.brightness,
    contrast: wallpaper.contrast,
    saturation: wallpaper.saturation,
    blur: wallpaper.blur,
    dim: wallpaper.dim,
    overlayColor: wallpaper.overlayColor,
    gradient: wallpaper.gradient,
    perScreen: perScreen,
  );
}

/// The editor's draft. Rebuilt when the Studio opens with a fresh spec.
final themeStudioDraftProvider =
    StateNotifierProvider.autoDispose<ThemeStudioController, ThemeStudioState>(
  (ref) => throw UnimplementedError(
      'Override with the initial spec when opening the Studio.'),
);
