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