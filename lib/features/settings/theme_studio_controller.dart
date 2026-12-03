import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme_spec.dart';

/// Selection ids used by the Theme Studio editor.
typedef StudioSelection = String;

class ThemeStudioState {
  const ThemeStudioState({
    required this.draft,
    required this.selection,
    required this.dirty,
    required this.canUndo,
    required this.canRedo,
  });
  final ThemeSpec draft;
  final StudioSelection? selection;
  final bool dirty;
  final bool canUndo;
  final bool canRedo;

  ThemeStudioState copyWith({
    ThemeSpec? draft,
    StudioSelection? selection,
    bool clearSelection = false,
    bool? dirty,
    bool? canUndo,
    bool? canRedo,
  }) {
    return ThemeStudioState(
      draft: draft ?? this.draft,
      selection: clearSelection ? null : (selection ?? this.selection),
      dirty: dirty ?? this.dirty,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
    );
  }
}

/// Holds the theme under edition, fully isolated from the active theme.
/// Undo/redo snapshots are immutable [ThemeSpec] values; continuous
/// mutations sharing the same [group] label coalesce into one entry so
/// sliders do not flood the history.
class ThemeStudioController extends StateNotifier<ThemeStudioState> {
  ThemeStudioController({required ThemeSpec initial})
      : _undo = <ThemeSpec>[],
        _redo = <ThemeSpec>[],
        _lastGroup = null,
        super(ThemeStudioState(
          draft: initial,
          selection: null,
          dirty: false,
          canUndo: false,
          canRedo: false,
        ));

  final List<ThemeSpec> _undo;
  final List<ThemeSpec> _redo;
  String? _lastGroup;

  ThemeSpec get draft => state.draft;

  /// Public read-only view of the state (StateNotifier.state is protected
  /// outside the class); the screen listens to this notifier directly.
  ThemeStudioState get view => state;

  void select(StudioSelection? componentId) {
    state = state.copyWith(selection: componentId);
  }

  /// Applies [mutate] to the draft, recording one history entry. Pass the
  /// same [group] label for continuous gestures (sliders) to coalesce.
  void mutate(ThemeSpec Function(ThemeSpec spec) mutate, {String? group}) {
    final previous = state.draft;
    final next = mutate(previous);
    if (identical(next, previous)) return;
    final coalesce = group != null && group == _lastGroup && _undo.isNotEmpty;
    if (!coalesce) {
      _undo.add(previous);
      if (_undo.length > 100) _undo.removeAt(0);
    }
    _lastGroup = group;
    _redo.clear();
    state = state.copyWith(
      draft: next,
      dirty: true,
      canUndo: true,
      canRedo: false,
    );
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(state.draft);
    final previous = _undo.removeLast();
    _lastGroup = null;
    state = state.copyWith(
      draft: previous,
      dirty: true,
      canUndo: _undo.isNotEmpty,
      canRedo: true,
    );
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(state.draft);
    final next = _redo.removeLast();
    _lastGroup = null;
    state = state.copyWith(
      draft: next,
      dirty: true,
      canUndo: true,
      canRedo: _redo.isNotEmpty,
    );
  }

  /// Restores the draft back to [base], keeping one history entry.
  void restore(ThemeSpec base) {
    mutate((_) => base);
  }

  /// Marks the draft as saved (no pending changes).
  void markSaved() {
    _undo.clear();
    _redo.clear();
    _lastGroup = null;
    state = state.copyWith(dirty: false, canUndo: false, canRedo: false);
  }
}

/// The editor's draft. Rebuilt when the Studio opens with a fresh spec.
final themeStudioDraftProvider =
    StateNotifierProvider.autoDispose<ThemeStudioController, ThemeStudioState>(
  (ref) => throw UnimplementedError(
      'Override with the initial spec when opening the Studio.'),
);
