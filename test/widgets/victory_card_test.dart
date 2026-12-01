import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/models/victory_stats.dart';
import 'package:meridian/services/victory_card_export.dart';
import 'package:meridian/widgets/share/victory_card.dart';

Widget _host(Widget child, Locale locale) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

VictoryStats stats({
  int focus = 270,
  int tasks = 5,
  int streak = 12,
  int habits = 3,
}) =>
    VictoryStats(
      date: DateTime(2026, 11, 18, 21),
      focusMinutes: focus,
      tasksDone: tasks,
      streakDays: streak,
      habitsDone: habits,
    );

void main() {
  group('formatVictoryDuration', () {
    test('hours and minutes, without a useless "0h"', () {
      expect(formatVictoryDuration(270), '4h 30m');
      expect(formatVictoryDuration(120), '2h');
      expect(formatVictoryDuration(25), '25m');
      expect(formatVictoryDuration(60), '1h');
      expect(formatVictoryDuration(0), '0m');
      expect(formatVictoryDuration(12 * 60 + 59), '12h 59m');
    });
  });

  group('VictoryStats', () {
    test('has something to show only with a task done or focus time', () {
      expect(stats(focus: 0, tasks: 0).hasAnything, isFalse);
      expect(stats(focus: 25, tasks: 0).hasAnything, isTrue);
      expect(stats(focus: 0, tasks: 1).hasAnything, isTrue);
    });
  });

  group('VictoryCard', () {
    void bigScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2; // 600 x 1200 logical: room for 360 x 640
      addTearDown(tester.view.reset);
    }

    for (final locale in const [Locale('en'), Locale('ar'), Locale('ru')]) {
      for (final format in VictoryCardFormat.values) {
        testWidgets('${locale.languageCode} / ${format.name}: renders, no overflow',
            (tester) async {
          bigScreen(tester);
          await tester.pumpWidget(_host(VictoryCard(stats: stats(), format: format), locale));
          await tester.pump();
          expect(tester.takeException(), isNull);
          final l10n = AppLocalizations.of(tester.element(find.byType(VictoryCard)))!;
          expect(find.text('Meridian'), findsOneWidget);
          expect(find.text(l10n.victoryCardKicker), findsOneWidget);
          expect(find.text('4h 30m'), findsOneWidget); // 270 min
        });
      }
    }

    testWidgets('extreme numbers and a bare day still fit', (tester) async {
      bigScreen(tester);
      for (final s in [
        stats(focus: 12 * 60 + 59, tasks: 120, streak: 365, habits: 25),
        stats(focus: 0, tasks: 3, streak: 0, habits: 0), // tasks-led, no panel
        stats(focus: 40, tasks: 0, streak: 1, habits: 0), // focus only
      ]) {
        for (final format in VictoryCardFormat.values) {
          await tester.pumpWidget(
              _host(VictoryCard(stats: s, format: format), const Locale('ar')));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('a day without focus time leads with the task count', (tester) async {
      bigScreen(tester);
      await tester.pumpWidget(
          _host(VictoryCard(stats: stats(focus: 0, tasks: 7)), const Locale('en')));
      await tester.pump();
      expect(find.text('7'), findsWidgets);
      expect(find.text('Tasks done'), findsOneWidget);
    });

    testWidgets('exports a PNG at story size (1080 x 1920) and post size (1080 x 1080)',
        (tester) async {
      bigScreen(tester);
      for (final entry in {
        VictoryCardFormat.story: 1920,
        VictoryCardFormat.post: 1080,
      }.entries) {
        final key = GlobalKey();
        await tester.pumpWidget(_host(
          RepaintBoundary(
              key: key, child: VictoryCard(stats: stats(), format: entry.key)),
          const Locale('en'),
        ));
        await tester.pump();

        final png = await tester.runAsync(() => VictoryCardExport.capture(key));
        expect(png, isNotNull);
        final bytes = Uint8List.fromList(png!);
        // PNG signature, then the IHDR chunk: width and height, big-endian.
        expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
        final header = ByteData.sublistView(bytes, 16, 24);
        expect(header.getUint32(0), 1080);
        expect(header.getUint32(4), entry.value);
      }
    });

    testWidgets('capturing a card that is not on screen gives null', (tester) async {
      expect(await VictoryCardExport.capture(GlobalKey()), isNull);
    });
  });
}
