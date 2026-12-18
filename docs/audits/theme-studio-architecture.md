# Desky Theme Studio — auditoria arquitetural

Data: 2026-12-02 · Base: branch `release/v1.3.0` (local, commits até `33e279b` + spec v2)
Método: inspeção direta + varreduras (grep) do worktree. Nenhum dado de produção.

## 1. Arquitetura geral

- Flutter desktop (Windows/macOS/Linux), Riverpod (StateNotifier + FutureProvider), go_router com 12 rotas em `lib/core/router/app_router.dart`: `/login`, `/home` (Timer), `/groups`, `/todo`, `/planner`, `/ranks`, `/store`, `/flashcards`, `/smartbook`, `/profile`, `/challenges`, `/notifications`.
- Shell compartilhado: `app_shell.dart` com `sidebar_nav.dart` (barra lateral) ou `classic_top_tabs.dart`, `app_title_bar.dart` (barra de título nativa-ish) e `global_theme_background.dart` (wallpaper global v1 do Studio).
- Persistência: `SharedPreferences` (chaves em `settings_repository.dart`), `flutter_secure_storage` (auth), arquivos em `Application Support` (`timer_media_store`, `themes/v1` do Studio).

## 2. Sistema de temas atual

- `theme_palette.dart`: 18 tokens (`background, surface, surfaceLight, card, border, primary, primaryDark, primaryLight, accent, accentDark, outline, textPrimary, textSecondary, textMuted, heatmapL1..L4`) + `id`, `nameKey`, `brightness`; 9 presets; `fromId` (fallback AMOLED).
- `app_theme.dart`: constrói `ThemeData` a partir da paleta (+ tipografia opcional do Studio).
- `theme_notifier.dart`: paleta ativa; sem preferência → segue o SO; escolha manual persistida; temas custom resolvidos por UUID via store.
- Studio v1 já entregue: `custom_theme.dart` (schema v1: paleta completa, fontes por papel, background image/preset, navigation), `dky_codec.dart` (v1+vídeo), `custom_theme_store.dart`, `theme_spec.dart` (**v2: superfícies glass, tipografia com outline/shadow/glow, wallpaper com efeitos e perScreen, overrides com herança**).

## 3. Cores fixas fora do núcleo (dividas para o Studio)

**342 referências `Color(0x…)`/`Colors.…` em 58 arquivos** fora de `lib/core/theme`. Piores ofensores:

| Refs | Arquivo |
|---|---|
| 34 | features/timer/timer_screen.dart |
| 21 | features/groups/group_leader_panel.dart |
| 17 | features/profile/profile_screen.dart |
| 16 | features/ranks/ranks_screen.dart |
| 16 | features/groups/group_detail_screen.dart |
| 15 | features/profile/widgets/delete_account_dialog.dart |
| 14 | features/auth/login_screen.dart |
| 13 | features/timer/widgets/subject_selector.dart |
| 12 | features/flashcards/flashcard_study_screen.dart |
| 10 | features/settings/widgets/custom_theme_editor_dialog.dart (próprio editor) |

Consequência: a cobertura de tema não é total. O Studio v2 precisa de (a) catálogo de IDs cobrindo os componentes reais, (b) migração gradual dos piores ofensores para tokens/sobrescritas, (c) fallback determinístico (cor herdada) enquanto a migração não chega.

## 4. Catálogo de telas e componentes (IDs estáveis)

Telas (de `app_router.dart`): `screen.login`, `screen.timer` (/home), `screen.groups`, `screen.todo`, `screen.planner`, `screen.ranks`, `screen.store`, `screen.flashcards`, `screen.smartbook`, `screen.profile`, `screen.challenges`, `screen.notifications`.

Componentes compartilhados: `sidebar.container`, `sidebar.item`, `sidebar.icon`, `sidebar.label`, `sidebar.profile`, `topTabs.container`, `topTabs.item`, `titleBar.container`, `notifications.badge`, `subjectChip.container`.

Timer: `timer.digits`, `timer.separator`, `timer.startButton`, `timer.pauseButton`, `timer.resetButton`, `timer.subjectSelector`, `timer.header`.

Genéricos: `buttons.primary`, `buttons.secondary`, `cards.container`, `dialogs.container`, `fields.input`, `appBar.title`.

O catálogo completo viverá em `theme_component_ids.dart` (extensível; IDs nunca reutilizados).

## 5. Propriedades visuais não vinculadas

Sombras, raios e gradientes existem hardcoded nos componentes (ex.: `BoxShadow` fixos em cards/dialogs, gradientes em botões do login). O spec v2 já modela tudo isso por superfície/override; a vinculação será por componente na camada `ResolvedTheme`.

## 6. `.dky`, fontes e mídia

- `.dky` atual: ZIP com `manifest.json` (schemaVersion 1) + assets; codec valida paths/magic bytes/hash/limites (80 MiB pacote, 50 MiB asset, vídeo já aceito). **v2 necessário**: `theme.json` (ThemeSpec) + `assets/fonts|images|videos/` + `preview.png`, com migração v1→v2 na importação.
- Fontes: `resolved_theme_fonts.dart` (FontLoader, aliases por tema+hash, fallback silencioso); **sem** suporte WOFF/WOFF2 (media_kit/FontLoader nativo aceita TTF/OTF — WOFF exigiria conversão; não prometer).
- Imagem/vídeo de fundo: Timer tem player próprio (media_kit, mute/loop/timeout/fallback); Studio v1 tem fundo global imagem/vídeo.

## 7. Persistência e recursos

- `themes/v1/<uuid>/` por tema; **v2**: `themes/v2/<uuid>/` com `theme.json` + assets por papel; staging + rename atomic; quota 50 temas / 500 MiB já existente no store v1 (reutilizar).
- Deduplicação por content hash já implementada no store.

## 8. Loja de temas

`store_screen.dart` existe (loja do YPT — itens/itens de loja do app oficial, NÃO loja de temas). **Não há loja de temas**; o Studio deve preparar `.dky` portátil + preview para publicação futura (fora do escopo v1 do Studio).

## 9. Plataformas

- Windows/macOS/Linux. Plugins: media_kit (vídeo), file_picker (11.x, API estática), path_provider, window_manager, shared_preferences, secure_storage.
- BackdropFilter (blur real) funciona nos três desktops via Impeller/Skia; custo por superfície — limitar número de superfícies com blur simultâneas e medir (cenário C).

## 10. Limitações técnicas

1. **BackdropFilter por superfície** salva apenas o que está ATRÁS dele na mesma camada — exige composição correta (wallpaper atrás, superfícies com clip).
2. **Vídeo**: uma instância global; evitar player por mini-preview (reusar o mesmo backend no Studio).
3. **342 cores fixas**: cobertura gradual; tela-tela no primeiro corte: Timer + shell (sidebar/tabs/title bar) + cards/dialogs/campos.
4. **Fontes WOFF/WOFF2**: sem conversor embutido — aceitar apenas TTF/OTF no primeiro corte (documentado).
5. **GIF animado**: suportado via Image (frames) mas sem controle de loop/velocidade fino — tratar como imagem animada ou converter; documentar limitação.
6. **Bateria/economia**: pausa do vídeo quando minimizado (WidgetsBindingObserver) — reutilizar padrão do TimerVideoBackground.