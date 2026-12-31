import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/ken_motion.dart';

/// Anvlòp tès : MaterialApp + Scaffold, opsyon disableAnimations.
Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    builder: (context, appChild) {
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: appChild!,
      );
    },
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('fonksyon pi yo', () {
    test('kenParticleCount sere anba 30', () {
      expect(kenParticleCount(0), 1);
      expect(kenParticleCount(-5), 1);
      expect(kenParticleCount(12), 12);
      expect(kenParticleCount(29), kenMaxParticles);
      expect(kenParticleCount(100), kenMaxParticles);
      expect(kenMaxParticles, lessThan(30));
    });

    test('koulè mood yo diferan', () {
      final colors = KenMood.values.map(kenMoodColor).toSet();
      expect(colors.length, KenMood.values.length);
    });

    test('palèt tèm : OLED nwa pi, Konfò Je cho', () {
      expect(
        kenThemePalette(KenThemeMode.oled).background,
        const Color(0xFF000000),
      );
      expect(
        kenThemePalette(KenThemeMode.konfoJe).background,
        isNot(kenThemePalette(KenThemeMode.oled).background),
      );
      for (final mode in KenThemeMode.values) {
        final palette = kenThemePalette(mode);
        expect(palette.foreground, isNot(palette.background));
      }
    });

    test('selil grate : kouvèti monte jous 100%', () {
      final cells = <int>{};
      const size = Size(300, 180);
      expect(kenScratchCoverage(cells, 10), 0);
      kenMarkScratchCells(cells, const Offset(150, 90), size, 30, 10);
      expect(kenScratchCoverage(cells, 10), greaterThan(0));
      expect(kenScratchCoverage(cells, 10), lessThan(1));
      for (var gy = 0; gy < 10; gy++) {
        for (var gx = 0; gx < 10; gx++) {
          kenMarkScratchCells(
            cells,
            Offset((gx + 0.5) * 30, (gy + 0.5) * 18),
            size,
            30,
            10,
          );
        }
      }
      expect(kenScratchCoverage(cells, 10), 1);
    });
  });

  testWidgets('ScratchReveal : grate 70% revele, yon sèl fwa', (tester) async {
    var revealed = 0;
    await tester.pumpWidget(_wrap(
      ScratchReveal(
        onRevealed: () => revealed++,
        child: Container(
          width: 300,
          height: 180,
          color: Colors.blue,
          child: const Center(child: Text('Sekrè')),
        ),
      ),
    ));
    expect(find.text('Gratter pou wè'), findsOneWidget);

    final topLeft = tester.getTopLeft(find.byType(ScratchReveal));
    for (final y in [15.0, 45.0, 75.0, 105.0, 135.0, 165.0]) {
      final gesture = await tester.startGesture(topLeft + Offset(5, y));
      await gesture.moveTo(topLeft + Offset(150, y));
      await gesture.moveTo(topLeft + Offset(295, y));
      await gesture.up();
      await tester.pump();
    }
    expect(revealed, 1);
    // Fondu voile la (350ms) fini : endis la disparèt.
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Gratter pou wè'), findsNothing);
    expect(find.text('Sekrè'), findsOneWidget);
  });

  testWidgets('ScratchReveal san animasyon : tape revele touswit',
      (tester) async {
    var revealed = 0;
    await tester.pumpWidget(_wrap(
      ScratchReveal(
        onRevealed: () => revealed++,
        child: Container(
          width: 300,
          height: 180,
          color: Colors.blue,
          child: const Center(child: Text('Sekrè')),
        ),
      ),
      disableAnimations: true,
    ));
    await tester.tap(find.byType(ScratchReveal));
    await tester.pump();
    expect(revealed, 1);
    expect(find.text('Gratter pou wè'), findsNothing);
  });

  testWidgets('BreathingLetter : tape louvri anvlòp 3D a', (tester) async {
    var opened = 0;
    await tester.pumpWidget(_wrap(
      BreathingLetter(
        onOpened: () => opened++,
        child: const Text('Lèt pou ou'),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(BreathingLetter));
    await tester.pump(const Duration(milliseconds: 250));
    // Particules yo an kou eksplozyon.
    expect(
      find.descendant(
        of: find.byType(BreathingLetter),
        matching: find.byType(CustomPaint),
      ),
      findsWidgets,
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(opened, 1);
    final opacity = tester.widget<Opacity>(
      find
          .descendant(
            of: find.byType(BreathingLetter),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(opacity.opacity, 1);
    // Fèmen l ankò san erè.
    await tester.tap(find.byType(BreathingLetter));
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('PhotoPin : bulle AnimatedScale + radar', (tester) async {
    bool? toggled;
    await tester.pumpWidget(_wrap(
      PhotoPin(
        onToggled: (v) => toggled = v,
        child: const Text('Foto sa a'),
      ),
    ));
    AnimatedScale scaleWidget() => tester.widget<AnimatedScale>(
          find.descendant(
            of: find.byType(PhotoPin),
            matching: find.byType(AnimatedScale),
          ),
        );
    expect(scaleWidget().scale, 0);
    await tester.tap(find.byType(PhotoPin));
    await tester.pump(const Duration(milliseconds: 350));
    expect(toggled, isTrue);
    expect(scaleWidget().scale, 1);
    await tester.tap(find.byType(PhotoPin));
    await tester.pump(const Duration(milliseconds: 350));
    expect(scaleWidget().scale, 0);
  });

  testWidgets('PromiseCardCheck : koche + tape', (tester) async {
    bool? changed;
    Widget card(bool checked) => _wrap(
          PromiseCardCheck(
            title: 'M ap vini demen',
            subtitle: 'Pwomès',
            checked: checked,
            onChanged: (v) => changed = v,
          ),
        );
    await tester.pumpWidget(card(false));
    await tester.tap(find.text('M ap vini demen'));
    expect(changed, isTrue);
    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('M ap vini demen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CalmRead : appui long louvri, tape deyò fèmen', (tester) async {
    await tester.pumpWidget(_wrap(
      const CalmRead(
        expandedChild: Text('Gwo tèks kalm', style: TextStyle(fontSize: 28)),
        child: Text('Ti tèks'),
      ),
    ));
    expect(find.text('Gwo tèks kalm'), findsNothing);
    await tester.longPress(find.text('Ti tèks'));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Gwo tèks kalm'), findsOneWidget);
    // Tape nan kwen an (deyò kontni an) : fèmti elastik 320ms.
    await tester.tapAt(const Offset(12, 12));
    await tester.pump(); // demare ticker fèmti a
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(); // frame apre retire OverlayEntry a
    expect(find.text('Gwo tèks kalm'), findsNothing);
    expect(find.text('Ti tèks'), findsOneWidget);
  });

  testWidgets('ChronologyGlow : pulse deklanche glow bref la', (tester) async {
    Widget glow(int pulse) => _wrap(
          ChronologyGlow(
            pulse: pulse,
            child: Container(
              width: 200,
              height: 60,
              color: Colors.white,
              child: const Text('Mesaj sib'),
            ),
          ),
        );
    await tester.pumpWidget(glow(0));
    await tester.pumpWidget(glow(1));
    await tester.pump(const Duration(milliseconds: 350));
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ChronologyGlow),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.boxShadow, isNotEmpty);
    expect(decoration.boxShadow!.first.color.a, greaterThan(0.1));
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
  });

  testWidgets('MoodGlow : AnimatedSwitcher ant Or ak Rose', (tester) async {
    Widget mood(KenMood m) => _wrap(
          MoodGlow(mood: m, child: const Text('Atitid')),
        );
    await tester.pumpWidget(mood(KenMood.or));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(
        of: find.byType(MoodGlow),
        matching: find.byType(AnimatedSwitcher),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(mood(KenMood.rose));
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Atitid'), findsOneWidget);
    await tester.pumpWidget(mood(KenMood.bleu));
    await tester.pump(const Duration(milliseconds: 550));
    expect(tester.takeException(), isNull);
  });

  testWidgets('LiveChecklist : koche trase + barrure fluide', (tester) async {
    int? toggledIndex;
    bool? toggledDone;
    Widget list(bool done) => _wrap(
          LiveChecklist(
            items: [
              KenChecklistItem('Achte pen', done: done),
              const KenChecklistItem('Rele manman'),
            ],
            onToggle: (i, d) {
              toggledIndex = i;
              toggledDone = d;
            },
          ),
        );
    await tester.pumpWidget(list(false));
    await tester.tap(find.text('Achte pen'));
    expect(toggledIndex, 0);
    expect(toggledDone, isTrue);
    await tester.pumpWidget(list(true));
    await tester.pump(const Duration(milliseconds: 450));
    final strike = tester.widget<FractionallySizedBox>(
      find
          .descendant(
            of: find.byType(LiveChecklist),
            matching: find.byType(FractionallySizedBox),
          )
          .first,
    );
    expect(strike.widthFactor, 1);
  });

  testWidgets('AudioSecondBounce : rebond lè lekti rive nan sib la',
      (tester) async {
    Widget wave(double second, {int pulse = 0}) => _wrap(
          SizedBox(
            width: 280,
            child: AudioSecondBounce(
              progress: second / 10,
              currentSecond: second,
              targetSecond: 5,
              bouncePulse: pulse,
            ),
          ),
        );
    KenWavePainter painter() {
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(AudioSecondBounce),
          matching: find.byType(CustomPaint),
        ),
      );
      return paint.painter! as KenWavePainter;
    }

    await tester.pumpWidget(wave(4.9));
    expect(painter().bounce, 0);
    await tester.pumpWidget(wave(5.0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(painter().bounce, greaterThan(0));
    expect(painter().bounce, lessThan(1));
    await tester.pump(const Duration(milliseconds: 450));
    // Deklanchman manyèl ak bouncePulse.
    await tester.pumpWidget(wave(6, pulse: 1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(painter().bounce, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('Ambiance24h : lapli, zetwal, konfeti (< 30 particules)',
      (tester) async {
    for (final ambiance in KenAmbiance.values) {
      await tester.pumpWidget(_wrap(
        SizedBox(
          width: 300,
          height: 200,
          child: Ambiance24h(ambiance: ambiance, particleCount: 100),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(Ambiance24h),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = paint.painter! as KenAmbiancePainter;
      expect(painter.count, lessThan(30));
      expect(painter.ambiance, ambiance);
      expect(tester.takeException(), isNull);
    }
    // Overlay sou yon child.
    await tester.pumpWidget(_wrap(
      const Ambiance24h(
        ambiance: KenAmbiance.etoiles,
        child: SizedBox(width: 200, height: 120, child: Text('Nwit')),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Nwit'), findsOneWidget);
  });

  testWidgets('AuraRing + BirthdaySparkle + BioFadeSlide', (tester) async {
    await tester.pumpWidget(_wrap(
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AuraRing(child: CircleAvatar(child: Text('K'))),
          BirthdaySparkle(),
          BioFadeSlide(child: Text('Bio Kendy')),
        ],
      ),
    ));
    // Bio a kòmanse envizib, li fini vizib nèt.
    Opacity bioOpacity() => tester.widget<Opacity>(
          find.descendant(
            of: find.byType(BioFadeSlide),
            matching: find.byType(Opacity),
          ),
        );
    expect(bioOpacity().opacity, lessThan(0.1));
    await tester.pump(const Duration(milliseconds: 600));
    expect(bioOpacity().opacity, 1);
    expect(find.text('🎂'), findsOneWidget);
    expect(find.text('K'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('BioFadeSlide san animasyon : vizib touswit', (tester) async {
    await tester.pumpWidget(_wrap(
      const BioFadeSlide(child: Text('Bio')),
      disableAnimations: true,
    ));
    await tester.pump();
    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(BioFadeSlide),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, 1);
  });

  testWidgets('KenThemeTransition : AnimatedContainer 250ms mòd yo',
      (tester) async {
    Widget themed(KenThemeMode mode) => _wrap(
          KenThemeTransition(
            mode: mode,
            padding: const EdgeInsets.all(16),
            child: const Text('Tèm'),
          ),
        );
    await tester.pumpWidget(themed(KenThemeMode.pre));
    await tester.pumpWidget(themed(KenThemeMode.oled));
    final container = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byType(KenThemeTransition),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(container.duration, const Duration(milliseconds: 250));
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFF000000));
    await tester.pump(const Duration(milliseconds: 300));
    for (final mode in KenThemeMode.values) {
      await tester.pumpWidget(themed(mode));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Tèm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'disableAnimations : okenn animasyon repetitif (pumpAndSettle pase)',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MoodGlow(mood: KenMood.or, child: Text('Mood')),
          AuraRing(child: CircleAvatar(child: Text('K'))),
          BirthdaySparkle(),
          PhotoPin(child: Text('Bulle')),
          SizedBox(
            width: 200,
            height: 100,
            child: Ambiance24h(ambiance: KenAmbiance.pluie),
          ),
          BreathingLetter(child: Text('Lèt')),
        ],
      ),
      disableAnimations: true,
    ));
    // Si yon controller t ap repete, pumpAndSettle ta timeout.
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dispose : tout widget repetitif yo netwaye pwòp',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MoodGlow(mood: KenMood.rose, child: Text('Mood')),
            AuraRing(child: CircleAvatar(child: Text('K'))),
            BirthdaySparkle(),
            PhotoPin(child: Text('Bulle')),
            SizedBox(
              width: 200,
              height: 100,
              child: Ambiance24h(ambiance: KenAmbiance.confettis),
            ),
            BreathingLetter(child: Text('Lèt')),
            ScratchReveal(
              child: SizedBox(width: 200, height: 100, child: Text('S')),
            ),
          ],
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    // Retire tout bagay : okenn ticker/timer ki rete dwe fè tès la echwe.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
