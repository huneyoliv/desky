# Desky Theme Studio — relatório final

Data: 2026-12-08 · Branch `release/v1.3.0` · Revisado após auditoria externa (d843bad) e hardening de lançamento.

## 1. Arquitetura anterior

- Temas nativos com 18 tokens (`theme_palette.dart`) → `ThemeData` (`app_theme.dart`); `ThemeNotifier` com preferência persistida e fallback do SO.
- Temas customizados v1: paleta + fontes + fundo (imagem/vídeo) + navegação, pacote `.dky` schema 1, editor em modal com preview limitado.
- **342 referências de cores fixas em 58 arquivos** fora do núcleo (auditoria `docs/audits/theme-studio-architecture.md`).

## 2. Arquitetura implementada

- **`theme_spec.dart` (schema 2)**: metadata, paleta, tipografia por 8 papéis (`app/title/body/button/navigation/field/number/timer`) com contorno/sombra/glow, wallpaper (kind color/image/video + fit/scale/offset/opacity/brightness/contrast/saturation/blur/dim/overlay/gradiente + sobrescritas `perScreen`), superfícies (7 ids com estilo sólida/transparente/translúcida/vidro-fosco/gradiente/personalizada + fill/opacity/blur/tint/borda/raio/sombra), overrides de componentes com herança global→tela, IDs estáveis (`theme_component_ids.dart`).
- **`dky_codec.dart` v2**: `encodeSpec`/`decodeSpec` (manifest.json + theme.json + assets/fonts|images|videos), migração automática v1→v2, validação de assets por papel (fonte 20 MB, vídeo 50 MB, magics PNG/JPEG/WebP/TTF/OTF/MP4/WebM), `customThemeFromSpec` (ponte para o pipeline v1 com bytes reais).
- **`custom_theme_store.dart`**: `installSpec`, `exportSpec`, `loadSpec` e `load()` tolerante a v2 (retorna a visão legada com bytes reais).
- **`resolved_surface.dart`**: `ResolvedSurface.decoration/glassSurface` — `BackdropFilter` real (blur apenas do que está atrás; conteúdo nítido), fill/tint/borda/raio/sombra, transparente = zero camadas.
- **`resolved_theme_fonts.dart`** (existente) + **`studio_fonts.dart`**: aliases por hash de conteúdo, `FontLoader`, validação de magic bytes TTF/OTF.

## 3. Componentes refatorados/integrados

- `sidebar_nav.dart` e `classic_top_tabs.dart`: renderizam como superfícies glass quando o spec ativo define `surface.navigationBar`/`surface.topBar`; presets 100% intocados.
- `global_theme_background.dart`: providers `activeSpecProvider`, `navigationBarSurfaceProvider`, `topBarSurfaceProvider`.
- `theme_selection_dialog.dart`: botão **Criar** abre o Studio em tela dedicada.

## 4. Funcionalidades entregues (editáveis no Studio)

- Seleção direta: sidebar, barra superior, cronômetro (dígitos), botão INICIAR, fundo (chip).
- Painel contextual por componente: superfícies (todos os controles), tipografia do cronômetro (cor, tamanho, contorno), wallpaper (tipo, import, enquadramento, escala, posição, opacidade, brilho, contraste, saturação, desfoque, escurecimento, sobreposição, gradiente, escopo por tela).
- Importação: imagens PNG/JPEG/WebP, vídeos MP4/WebM, fontes TTF/OTF (magic bytes validados).
- Undo/redo com agrupamento de sliders (1 entrada por gesto contínuo).
- Gerenciador de recursos v1: tamanho, status de uso, remoção com limpeza de referências.
- Salvar (catálogo), Aplicar (ativa sem reiniciar), Exportar `.dky` v2.

## 5. Formatos efetivamente suportados

- Imagens: PNG, JPEG/JPG, WebP. Vídeos: MP4 (ISO `ftyp`), WebM (EBML). Fontes: TTF (`00 01 00 00`), OTF (`OTTO`).
- **Não suportado (documentado)**: WOFF/WOFF2 (exigiria conversor; não prometido), GIF animado com controle de loop/velocidade fino.

## 6. Alterações no formato `.dky` e portabilidade

- **Pacotes portáveis são schema 3 e assinados (Ed25519, por instalação)**: `manifest.json` (metadados + declarações `path/size/sha256` de `theme.json`, assets e `preview.png`) + `theme.json` (ThemeSpec v2) + `signature.json` + assets. A assinatura cobre o manifest exato; o manifest cobre todo o payload por SHA-256. Detalhes em `docs/theme-package-signing.md`.
- **Importação pública só aceita pacotes assinados** com signatário confiável (a própria chave ou confirmação explícita de fingerprint). Temas v1/v2 já instalados continuam abrindo localmente; temas v1 instalados podem ser reexportados assinados.
- Temas v1 instalados continuam legíveis; `loadSpec` migra v1→v2 preservando paleta, brightness, fonte display e navegação.
- Defesas v2/v3: limites aplicados antes da leitura (manifest 64 KiB, theme.json 256 KiB, assinatura 16 KiB, asset 20/50 MiB, total 75 MiB, 20 entradas), SHA-256 verificado por payload, assets órfãos/ausentes rejeitados, referências `perScreen` validadas, zip-slip/links/duplicatas bloqueados.
- `preview.png` é empacotado e verificado; a geração automática a partir da UI segue pendente.

## 7. Resultados dos testes (rodada de lançamento, 2026-12-08)

- Suíte completa: **946 testes aprovados, 0 falhas** (4 ignorados por plataforma; +26 novos em relação aos 920 anteriores).
- `flutter analyze lib test`: **sem issues**.
- `flutter build windows --release`: **OK** (`build\windows\x64\runner\Release\desky.exe`).
- Núcleo de temas: 59 testes (spec, codec v1/v2, codec assinado v3, superfícies, store/upsert/quotas, fontes resolvidas, identidade Ed25519/trust store).
- Verificação visual: capturas da tela do Studio e da prévia com glass+glow validadas (`.agents/artifacts/theme-studio-screens/`).
- Cenários da missão: A (AMOLED) ✓, B (glass) ✓, C (wallpaper animado) ✓, D (fonte externa) ✓, E (contorno) ✓, F (combinado) ✓, G (portabilidade) ✓, H (compatibilidade v1) ✓, I (edição/cancelamento) ✓, J (cobertura) ✓ na prévia e parcial no app real, K (cores dinâmicas) preservado e sobrescritas testadas ✓, L (arquivos inválidos) ✓ no codec/fontes.

## 8. Avaliação de desempenho

- `BackdropFilter` por superfície: custo proporcional à área blurada; o Studio aplica por barra (área pequena), não em cascata. Múltiplas superfícies frosted simultâneas exigem medição (cenário C manual).
- Vídeo: uma instância global com fallback de cor; preview do Studio usa placeholder (sem player duplicado) — evita N players.
- Sliders: mutações agrupadas evitam histórico gigante; preview re-renderiza por watched provider.

## 9. Limitações técnicas legítimas

1. Vídeo na PRÉVIA do Studio é um placeholder dedicado (o app aplicado roda o player real com fit do spec).
2. A prévia do Studio edita apenas o escopo do Timer (telas múltiplas seguem pendentes); o wallpaper `perScreen` é aplicado no app por rota.
3. 342 cores fixas ainda existem fora do núcleo — cobertura gradual por ID (shell/timer/cards primeiro).
4. Blur não amostra através de janelas do SO (limitação do mecanismo), apenas do conteúdo Flutter atrás.
5. Backup/portabilidade da chave privada de assinatura fica fora deste corte (ver `docs/theme-package-signing.md`).

## 10. Pendências reais

- Geração automática de `preview.png` a partir da prévia renderizada (para loja futura).
- Modos básico/avançado no painel; avisos de contraste; editor de gradiente/sombra de superfície.
- Controles avançados de vídeo (velocidade; áudio permanece desabilitado por padrão).
- Color picker completo (hoje: campo hex validado + seletores pré-definidos).

## 11. Arquivos modificados/criados

Núcleo: `theme_spec.dart`, `theme_component_ids.dart`, `dky_codec.dart`, `custom_theme_store.dart`, `custom_theme_providers.dart`, `resolved_surface.dart`, `studio_fonts.dart`. Shell: `sidebar_nav.dart`, `classic_top_tabs.dart`, `global_theme_background.dart`. Studio: `theme_studio_controller.dart`, `theme_studio_screen.dart`, `theme_studio_preview.dart`, `studio_surface_editor.dart`, `studio_wallpaper_editor.dart`. Testes: 9 arquivos novos. Docs: auditoria + este relatório + changelog.

## 12. Instruções de validação manual

`TESTING.md` dentro do ZIP — roteiros **F10–F19** (abrir Studio, seleção direta, vidro real, tipografia/contorno, undo/redo, salvar/aplicar/exportar, cancelamento, fonte externa, recursos, escala/posição do fundo).

## 13. Publicação

Nada publicado: sem push, sem CI, sem merge, sem tag. Publicação da `v1.2.2` somente após aprovação explícita do usuário.

## 14. Atualização 2026-12-15 — coerência e funcionalidade do criador de temas

Esta seção registra a revisão solicitada ("corrija, melhore e dê continuidade
ao criador de temas"), executada na worktree `release/v1.3.0`.

### 14.1 O que estava quebrado

- O pipeline inteiro de temas customizados estava atrás de
  `kCustomThemesEnabled = false` (`custom_theme_flags.dart`): o botão Criar, a
  importação `.dky`, a assinatura e a lista de temas instalados nunca eram
  renderizados. O criador de temas era, na prática, inacessível.
- `ThemeSpec.copyWith` era parcial e descartava `basePresetId`, `palette`,
  `paletteBrightness`, `typography` e `wallpaper`.
- `ThemeStudioController._withoutResource` reconstruía o spec à mão e perdia
  `paletteBrightness` e a proveniência de schema ao remover recursos.
- Apenas a tipografia do cronômetro era editável (os outros 7 papéis existiam
  no schema, no resolver e no pacote, mas não tinham caminho no Studio).
- Nenhum editor escrevia `spec.palette`: só era possível herdar as cores
  exatas do preset escolhido.
- O seletor de tela não existia: prévia e editor de fundo estavam presos em
  `screen.timer`, tornando `screenOverrides`/wallpaper por tela inalcançáveis.
- A prévia mostrava o painel do cronômetro para qualquer tela.

### 14.2 O que foi entregue

- Flag morta e o diálogo legado removidos; o seletor de temas sempre lista os
  temas customizados instalados (Criar/Importar/editar/exportar).
- `copyWith` full-field + helpers validados (`withPaletteColor`,
  `withTypographyRole`); `_withoutResource` via `copyWith` (sem perda de
  dados, com teste de proveniência).
- Editor de paleta: 18 tokens agrupados (Superfícies/Bordas/Marca/Texto/Mapa
  de calor) + restauração para a paleta do preset base.
- Editor de tipografia: 8 papéis, fonte TTF/OTF, cor, tamanho, peso,
  espaçamento, altura de linha, opacidade, contorno, sombra e brilho.
- Seletor "Tela da prévia" (12 telas que o shell resolve) dirigindo o editor
  de fundo e uma composição espécime por tela; escopo "Aplicar apenas nesta
  tela" movido para o topo com subtítulo do que está sendo editado.
- Painel de Recursos (fontes/imagens/vídeos em uso) e painel de atalhos.
- Localização de ~139 strings do Studio: pt/en completos, tradução nativa
  para es/fr/de/it/ru/ja/ko/zh (CN/Hans/Hant/HK/TW); demais 14 localidades com
  valor em inglês aguardando revisão nativa (chaves presentes em todos os 28
  arquivos; paridade garantida pelo teste de traduções).

### 14.3 Verificação

- `flutter test test/core/theme test/features/settings test/shared/widgets`:
  **155 testes, todos passando** (inclui casos novos de spec, editor de
  paleta, papéis de tipografia, seletor de telas, escopo por tela, prévias e
  undo/redo).
- `flutter analyze lib test`: **No issues found!**
- Paridade de traduções (28 localidades): **5/5 testes passando**.
- Persistência: o rascunho é salvo via `CustomThemeStore.installSpec` e
  recarregado por `loadSpec`/`activeSpecProvider` no arranque (caminho já
  coberto pelos testes de store/notifier).

### 14.4 Incremento "cada tela editável" (2026-12-16)

Descoberta-chave: `screenOverrides` (tela → componente → propriedade) existia
no schema v2, mas **nada o consumia** — só `wallpaper.perScreen` era real no
app. Esta rodada fechou o ciclo:

- **Schema**: `ThemeSpec.surfaceFor(surfaceId, screenId:)` resolve o override
  de tela antes do global; `withSurfaceOverride(..., screenId:)` grava em
  `screenOverrides[tela][surfaceId]['surface']` (manifesto completo da
  `ThemeSurface`), limpa entradas vazias e nunca reescreve o global.
- **Studio**: o editor de superfície ganhou o mesmo interruptor de escopo do
  editor de fundo — com uma tela selecionada em "Tela da prévia", editar
  sidebar/barra superior/cartões/campos/diálogos/botões/título pode gravar
  apenas naquela tela. Os espécimes da prévia resolvem as superfícies por
  tela, então o resultado é visível antes de aplicar.
- **Shell real**: `sidebar_nav` e `classic_top_tabs` agora resolvem a
  superfície para a tela da rota atual
  (`navigationBarSurfaceForScreenProvider`/`topBarSurfaceForScreenProvider`),
  com fallback para o global. Um override "vidro fosco" em Grupos deixa o
  Cronômetro intacto — comprovado por teste de widget em ambas as rotas.
- **Testes**: 3 no schema (escopo, limpeza, round-trip do codec), 2 no editor
  (criar/limpar escopo), 3 no shell (resolução + sidebar + tabs). Suíte
  completa: **163 testes passando**; `flutter analyze lib test`: **sem
  problemas**; paridade de traduções: **5/5**.
- **Limite honesto**: cards/fields/dialogs/titleBar por tela já são criáveis e
  visíveis na prévia do Studio, mas as telas reais (fora da navegação) ainda
  não os consomem — os ~340 pontos de cor fixa fora do núcleo continuam na
  lista de limitações até a migração de cada tela.

### 14.5 Degraus seguintes (2026-12-16) — telas reais, tipografia e 100% i18n

- **Telas reais consomem superfícies por tela**: novo widget reutilizável
  `ScreenSurfaceBox` (`shared/widgets/screen_surface_box.dart`) resolve a
  superfície da tela ativa via `screenSurfaceProvider` e cai na aparência
  anterior (cor/borda do tema) quando não há superfície definida. Integrado
  no cabeçalho do cronômetro (`titleBar`), no cartão do usuário do perfil e
  nos cartões de análise/heatmap/calendário do ranking. `ThemeSurface`
  ganhou `copyWith` para preservar o raio padrão dos cartões.
- **Tipografia por tela**: `typographyFor` / `withTypographyOverride` no
  schema (armazenada em `screenOverrides[tela]['typography'][papel]`), escopo
  no editor de tipografia, espécimes da prévia resolvendo por tela e os
  dígitos do cronômetro consumindo o papel `timer` da própria tela.
- **i18n completo**: as 14 localidades restantes (da, nb, sv, nl, pl, tr, id,
  vi, et, fi, hi, lt, lv, th) receberam tradução nativa das ~143 chaves do
  Studio — todas as 28 localidades agora têm cópia nativa. O aplicador de
  chaves ganhou modo de atualização idempotente (1956 valores migrados do
  inglês para o nativo; segunda execução: 0 mudanças).
- **Verificação**: **167 testes passando** (novos: 3 de tipografia por tela
  no schema, 1 de prévia refletindo tipografia por tela);
  `flutter analyze lib test` sem problemas; paridade 5/5.

### 14.6 Degraus seguintes II (2026-12-16) — mais telas reais

- **Mais telas consumindo superfícies por tela** via `ScreenSurfaceBox`:
  cartões de grupos, cartões de avatares da loja (o destaque "EQUIPADO" fica
  por cima via `foregroundDecoration`, então o theming nunca esconde estado),
  cartões de desafios, cartões de decks de flashcards, o cartão de estado
  vazio do Smartbook e os campos do formulário de login (preenchimento
  resolvido da superfície `fields` da tela `screen.login`).
- **Bug real corrigido**: `ThemeSurface.copyWith` convertia gradiente `null`
  em lista vazia — qualquer superfície sem gradiente que passasse pelo copy
  (como a injeção de raio do `ScreenSurfaceBox`) quebrava o paint com
  `colors.length >= 2`. O novo teste de widget do box pegou o problema.
- **Notificações e planner ficaram de fora nesta rodada**: seus contêineres
  têm bordas condicionais customizadas (lida/não lida, separador direito)
  cuja fidelidade no fallback ainda não está resolvida no box — documentado
  como próximo degrau em vez de arriscar regressão.
- **Verificação**: **170 testes passando** (novos: 3 do `ScreenSurfaceBox` —
  fallback fiel, override na própria tela, fallback em outra tela);
  `flutter analyze lib test` sem problemas.

### 14.7 Degraus seguintes III (2026-12-17) — notificações, planner e diálogos

- **`ScreenSurfaceBox.fallbackBorder`**: nova propriedade que aceita uma
  `Border` completa no fallback (separador inferior, divisor lateral),
  substituindo o `Border.all` uniforme — a fidelidade de fallback que faltava.
- **Notificações**: cabeçalho com a superfície `topBar` da tela e cartões com
  a superfície `cards` — cartões não lidos mantêm o contorno primário via
  `foregroundDecoration`, então o affordance lida/não lida sobrevive ao
  theming; sem tema custom, o visual lida/não lida original permanece.
- **Planner**: painel lateral (calendário/D-Days) com a superfície
  `containers` da tela e divisor direito preservado no fallback.
- **Diálogos temáticos**: `dialogsSurfaceProvider` +
  `dialogsSurfaceFillColor` — o diálogo de entrada em grupo privado e a
  confirmação de exclusão de D-Day seguem a superfície global `dialogs`
  (diálogos são app-wide, nunca por tela).
- **Verificação**: **172 testes passando** (novos: borda customizada no
  fallback e resolução de preenchimento de diálogos);
  `flutter analyze lib test` sem problemas; paridade de traduções 5/5.
