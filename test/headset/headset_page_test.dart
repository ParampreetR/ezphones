import 'package:ezphones/headset/data/demo_headset_transport.dart';
import 'package:ezphones/headset/data/diagnostics_preferences.dart';
import 'package:ezphones/headset/data/headset_session.dart';
import 'package:ezphones/headset/presentation/headset_cubit.dart';
import 'package:ezphones/headset/presentation/headset_page.dart';
import 'package:ezphones/headset/protocol/air5.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryPreferences implements DiagnosticsPreferences {
  bool showRawFrames = false;

  @override
  Future<bool> readShowRawFrames() async => showRawFrames;

  @override
  Future<void> writeShowRawFrames(bool enabled) async =>
      showRawFrames = enabled;
}

Future<void> _mount(WidgetTester tester, {bool narrow = false}) async {
  final preferences = _MemoryPreferences();
  await tester.pumpWidget(
    BlocProvider(
      create: (_) => HeadsetCubit(
        HeadsetSession(
          DemoHeadsetTransport(),
          syncSpacing: Duration.zero,
          writeSpacing: Duration.zero,
        ),
        preferences: preferences,
      )..loadPreferences(),
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
        themeMode: narrow ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
          child: child!,
        ),
        home: const HeadsetPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _connect(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Connect'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Connect'));
  await tester.pumpAndSettle();
  expect(find.text('Choose a device'), findsOneWidget);
  await tester.tap(find.text('realme Buds Air 5').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'dashboard connects and displays omitted battery and confirmed mode',
    (tester) async {
      await _mount(tester);
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(3));
      expect(find.byType(SwitchListTile), findsNothing);
      await _connect(tester);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget);
      expect(find.text('76%'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Charging'), findsOneWidget);

      final selector = find.byType(SegmentedButton<ListeningMode>);
      await tester.ensureVisible(find.text('Transparency'));
      await tester.tap(find.text('Transparency'));
      await tester.pump();
      expect(find.text('Applying Transparency…'), findsOneWidget);
      expect(tester.widget<SegmentedButton<ListeningMode>>(selector).selected, {
        ListeningMode.anc,
      });
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(find.text('Applying Transparency…'), findsNothing);
      expect(tester.widget<SegmentedButton<ListeningMode>>(selector).selected, {
        ListeningMode.transparency,
      });

      final wind = find.widgetWithText(SwitchListTile, 'Wind noise control');
      await tester.ensureVisible(wind);
      expect(tester.widget<SwitchListTile>(wind).value, false);
      await tester.tap(wind);
      await tester.pump();
      expect(tester.widget<SwitchListTile>(wind).value, false);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(wind).value, true);
    },
  );

  testWidgets(
    '320 dp dashboard works with enlarged text, Find, diagnostics and Back',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _mount(tester, narrow: true);
      await _connect(tester);
      expect(find.byType(RadioListTile<ListeningMode>), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      final findRow = find.text('Find earbuds');
      await tester.ensureVisible(findRow);
      await tester.pumpAndSettle();
      await tester.tap(findRow);
      await tester.pumpAndSettle();
      expect(find.textContaining('Remove them from your ears'), findsOneWidget);
      await tester.tap(find.text('Start sound'));
      await tester.pumpAndSettle();
      expect(find.text('Start request sent'), findsOneWidget);
      await tester.tap(find.text('Stop sound'));
      await tester.pumpAndSettle();
      expect(find.text('Stop request sent'), findsOneWidget);

      await tester.tap(find.byTooltip('Diagnostics'));
      await tester.pumpAndSettle();
      expect(find.text('Show raw frames'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
      await tester.tap(find.text('Show raw frames'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsWidgets);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('No events yet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Stop request sent'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
