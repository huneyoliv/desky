import 'dart:async';
import 'dart:io';

import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:desky/shared/widgets/classic_top_tabs.dart';
import 'package:desky/shared/widgets/global_theme_background.dart';
import 'package:desky/features/timer/widgets/timer_video_background.dart';
import 'package:desky/shared/widgets/sidebar_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _pngHeader = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

const _mockUser = UserModel(
  id: 1,
  name: 'Estudante Teste',
  email: 'teste@example.com',
  studiconId: 1,
  jwtToken: 'token',
);

Color get _currentSurface => DeskyThemePalette.amoledLilac.surface;

CustomTheme _customTheme({
  required CustomThemeNavigation navigation,
  bool withImage = false,
}) =>
    CustomTheme.create(
      name: 'Tema Widget',
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: withImage
          ? const CustomThemeBackground.image('assets/wallpaper.png')
          : const CustomThemeBackground.preset('theme'),
      navigation: navigation,
      assets: withImage
          ? [
              CustomThemeAsset(path: 'assets/wallpaper.png', bytes: _pngHeader),
            ]
          : const [],
    );

class _FakeTimerNotifier extends TimerNotifier {
  _FakeTimerNotifier(TimerState initialState)
      : super(
          timerRepository: TimerRepository(),
          subjectRepository: SubjectRepository(),
        ) {
    state = initialState;
  }
}

List<Override> _navOverrides(Future<CustomTheme?> Function() active) => [
      authStateProvider.overrideWith(
        (ref) => AuthNotifier(AuthRepository())
          ..state = const AuthState(user: _mockUser),
      ),
      appTranslationProvider.overrideWith(
        (ref) => AppTranslationNotifier(ref)
          ..state = const AppTranslation(languageCode: 'pt'),
      ),
      unreadNotificationCountProvider.overrideWith((ref) => 0),
      timerNotifierProvider.overrideWith(
        (ref) => _FakeTimerNotifier(const TimerState(isRunning: false)),
      ),
      activeCustomThemeProvider.overrideWith((ref) => active()),
    ];

class _FakeVideoBackend implements TimerVideoBackend {
  @override
  Stream<Object?> get errors => const Stream.empty();

  @override
  Future<void> open(String path) async {}

  @override
  Future<void> setMuted(bool value) async {}

  @override
  Future<void> setLooping(bool value) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> dispose() async {}

  @override
  Widget build(BuildContext context, {BoxFit fit = BoxFit.cover}) =>
      const ColoredBox(color: Color(0xFF123456));
}

void main() {
  group('customNavigationTransparentProvider', () {
    test('so fica transparente com tema custom navigation.transparent',
        () async {
      final container = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith(
            (ref) async =>
                _customTheme(navigation: CustomThemeNavigation.transparent),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Enquanto carrega: solido (comportamento atual).
      expect(container.read(customNavigationTransparentProvider), isFalse);
      await container.read(activeCustomThemeProvider.future);
      expect(container.read(customNavigationTransparentProvider), isTrue);
    });

    test('custom solid e sem custom continuam solidos', () async {
      final solidContainer = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith(
            (ref) async =>
                _customTheme(navigation: CustomThemeNavigation.solid),
          ),
        ],
      );
      addTearDown(solidContainer.dispose);
      await solidContainer.read(activeCustomThemeProvider.future);
      expect(solidContainer.read(customNavigationTransparentProvider), isFalse);

      final nullContainer = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(nullContainer.dispose);
      await nullContainer.read(activeCustomThemeProvider.future);
      expect(nullContainer.read(customNavigationTransparentProvider), isFalse);
    });
  });

  group('customThemeBackgroundImageProvider', () {
    test('preset theme e sem custom devolvem null sem tocar no disco',
        () async {
      final presetContainer = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith(
            (ref) async =>
                _customTheme(navigation: CustomThemeNavigation.solid),
          ),
        ],
      );
      addTearDown(presetContainer.dispose);
      // Resolve a dependencia antes de ler o provider derivado: evita ler o
      // future de um build que sera substituido pelo rebuild da dependencia.
      await presetContainer.read(activeCustomThemeProvider.future);
      expect(
        await presetContainer.read(customThemeBackgroundImageProvider.future),
        isNull,
      );

      final nullContainer = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(nullContainer.dispose);
      await nullContainer.read(activeCustomThemeProvider.future);
      expect(
        await nullContainer.read(customThemeBackgroundImageProvider.future),
        isNull,
      );
    });

    test('com background.image resolve o arquivo instalado no store', () async {
      final temp = await Directory.systemTemp.createTemp('desky_bg_provider_');
      addTearDown(() async {
        try {
          if (await temp.exists()) await temp.delete(recursive: true);
        } catch (_) {}
      });
      final store = CustomThemeStore(rootDirectory: () async => temp);
      final theme = _customTheme(
        navigation: CustomThemeNavigation.transparent,
        withImage: true,
      );
      await store.installTheme(theme);

      final container = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith((ref) async => theme),
          customThemeStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      // Resolve the dependency before the derived provider so the awaited
      // future is not a stale build replaced by the dependency rebuild.
      await container.read(activeCustomThemeProvider.future);

      final file = await container
          .read(customThemeBackgroundImageProvider.future)
          .timeout(const Duration(seconds: 10));
      expect(file, isNotNull);
      expect(await file!.exists(), isTrue);
      expect(await file.readAsBytes(), _pngHeader);
    });

    test('video provider resolves the installed wallpaper file', () async {
      final temp = await Directory.systemTemp.createTemp('desky_bg_video_');
      addTearDown(() async {
        try {
          if (await temp.exists()) await temp.delete(recursive: true);
        } catch (_) {}
      });
      final store = CustomThemeStore(rootDirectory: () async => temp);
      final theme = CustomTheme.create(
        name: 'Video',
        author: 'Autor',
        palette: DeskyThemePalette.midnightNavy,
        fonts: const CustomThemeFonts(
          body: CustomThemeFont(family: 'Body'),
          display: CustomThemeFont(family: 'Display'),
          timer: CustomThemeFont(family: 'Timer'),
        ),
        background: const CustomThemeBackground.video('assets/wallpaper.mp4'),
        navigation: CustomThemeNavigation.transparent,
        assets: [
          CustomThemeAsset(
              path: 'assets/wallpaper.mp4', bytes: const [
                0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x6d, 0x70, 0x34, 0x32,
              ]),
        ],
      );
      await store.installTheme(theme);

      final container = ProviderContainer(
        overrides: [
          activeCustomThemeProvider.overrideWith((ref) async => theme),
          customThemeStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      await container.read(activeCustomThemeProvider.future);

      final file = await container
          .read(customThemeBackgroundVideoProvider.future)
          .timeout(const Duration(seconds: 10));
      expect(file, isNotNull);
      expect(await file!.exists(), isTrue);
    });
  });

  group('GlobalThemeBackground', () {
    testWidgets('sem tema custom mantem a saida identica a atual',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeCustomThemeProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(child: Text('CONTEUDO')),
            ),
          ),
        ),
      );
      await tester.pump();

      // A saida e identica a atual: nenhuma Stack/Image introduzida dentro
      // do widget (o MaterialApp pode ter Stack internos proprios).
      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(find.text('CONTEUDO'), findsOneWidget);
    });

    testWidgets("background preset 'theme' mantem a cor solida atual",
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeCustomThemeProvider.overrideWith(
              (ref) async =>
                  _customTheme(navigation: CustomThemeNavigation.solid),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(child: Text('CONTEUDO')),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(find.text('CONTEUDO'), findsOneWidget);
    });

    testWidgets('asset ausente (arquivo nulo) cai no fundo atual',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeCustomThemeProvider.overrideWith(
              (ref) async => _customTheme(
                navigation: CustomThemeNavigation.solid,
                withImage: true,
              ),
            ),
            // assetFile devolve null quando o arquivo nao existe mais.
            customThemeBackgroundImageProvider
                .overrideWith((ref) async => null),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(child: Text('CONTEUDO')),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(find.text('CONTEUDO'), findsOneWidget);
    });

    testWidgets('pinta o arquivo atras do conteudo com cover e scrim 0.45',
        (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('desky_bg_render_'),
      ))!;
      addTearDown(() async {
        try {
          if (await temp.exists()) await temp.delete(recursive: true);
        } catch (_) {}
      });
      // Arquivo PNG real (asset do repositorio) para o decoder do engine.
      final png = (await tester.runAsync(() async {
        final bytes = await File('assets/images/cloud.png').readAsBytes();
        return File('${temp.path}/wallpaper.png')..writeAsBytesSync(bytes);
      }))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customThemeBackgroundImageProvider.overrideWith((ref) async => png),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(child: Text('CONTEUDO')),
            ),
          ),
        ),
      );
      // Deixa o I/O e o decode reais acontecerem fora do zone fake-async e
      // pumpe ate a imagem resolvida chegar ao RawImage.
      var painted = false;
      for (var attempt = 0; attempt < 20 && !painted; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump();
        painted = tester
            .widgetList<RawImage>(find.byType(RawImage))
            .any((raw) => raw.image != null);
      }
      expect(painted, isTrue);

      final stack = tester.widget<Stack>(
        find.descendant(
          of: find.byType(GlobalThemeBackground),
          matching: find.byType(Stack),
        ),
      );
      expect(stack.children.length, 3);
      expect(stack.children.first, isA<Image>());
      expect(stack.children[1], isA<ColoredBox>());
      expect(stack.children.last, isA<Text>());

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.cover);
      final provider = image.image;
      expect(provider, isA<ResizeImage>());
      expect((provider as ResizeImage).width, 1920);

      final scrim = stack.children[1] as ColoredBox;
      expect(
        scrim.color,
        Colors.black.withValues(alpha: kCustomThemeBackgroundScrimOpacity),
      );
      expect(find.text('CONTEUDO'), findsOneWidget);
    });

    testWidgets('arquivo ilegivel nao quebra a arvore', (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('desky_bg_broken_'),
      ))!;
      addTearDown(() async {
        try {
          if (await temp.exists()) await temp.delete(recursive: true);
        } catch (_) {}
      });
      final missing = File('${temp.path}/sumiu.png');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customThemeBackgroundImageProvider
                .overrideWith((ref) async => missing),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(child: Text('CONTEUDO')),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('CONTEUDO'), findsOneWidget);
      final painted = tester
          .widgetList<RawImage>(find.byType(RawImage))
          .where((raw) => raw.image != null)
          .toList();
      expect(painted, isEmpty);
    });

    test('scrim fixo da etapa e 0.45', () {
      expect(kCustomThemeBackgroundScrimOpacity, 0.45);
    });
  });

  group('navegacao transparente vs solida', () {
    testWidgets('SidebarNav pinta transparente com navigation.transparent',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(
            () async =>
                _customTheme(navigation: CustomThemeNavigation.transparent),
          ),
          child: const MaterialApp(
            home: Scaffold(body: SidebarNav(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(SidebarNav),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(container.color, Colors.transparent);
    });

    testWidgets('SidebarNav mantem a cor solida sem custom', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(() async => null),
          child: const MaterialApp(
            home: Scaffold(body: SidebarNav(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(SidebarNav),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(container.color, _currentSurface);
    });

    testWidgets('SidebarNav mantem solido com custom navigation.solid',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(
            () async => _customTheme(navigation: CustomThemeNavigation.solid),
          ),
          child: const MaterialApp(
            home: Scaffold(body: SidebarNav(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(SidebarNav),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(container.color, _currentSurface);
    });

    testWidgets('SidebarNav mantem solido enquanto o tema carrega',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(
            () => Completer<CustomTheme?>().future,
          ),
          child: const MaterialApp(
            home: Scaffold(body: SidebarNav(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(SidebarNav),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(container.color, _currentSurface);
    });

    testWidgets('ClassicTopTabs pinta transparente com navigation.transparent',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(
            () async =>
                _customTheme(navigation: CustomThemeNavigation.transparent),
          ),
          child: const MaterialApp(
            home: Scaffold(body: ClassicTopTabs(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(ClassicTopTabs),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, Colors.transparent);
    });

    testWidgets('ClassicTopTabs mantem a cor solida sem custom',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _navOverrides(() async => null),
          child: const MaterialApp(
            home: Scaffold(body: ClassicTopTabs(currentRoute: '/home')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(ClassicTopTabs),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, _currentSurface);
    });

    testWidgets('video wallpaper renders looping player behind content',
        (tester) async {
      final videoFile = File('desky_fake_loop.mp4');
      addTearDown(() async {
        try {
          if (await videoFile.exists()) await videoFile.delete();
        } catch (_) {}
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customThemeBackgroundVideoProvider
                .overrideWith((ref) async => videoFile),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GlobalThemeBackground(
                videoBackendFactory: _FakeVideoBackend.new,
                child: Text('CONTEUDO'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TimerVideoBackground), findsOneWidget);
      expect(find.text('CONTEUDO'), findsOneWidget);
    });
  });
}
