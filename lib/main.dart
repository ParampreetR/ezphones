import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'headset/data/demo_headset_transport.dart';
import 'headset/data/diagnostics_preferences.dart';
import 'headset/data/headset_session.dart';
import 'headset/presentation/headset_cubit.dart';
import 'headset/presentation/headset_page.dart';

void main() {
  runApp(
    BlocProvider(
      create: (_) => HeadsetCubit(
        HeadsetSession(DemoHeadsetTransport()),
        preferences: SharedDiagnosticsPreferences(),
      )..loadPreferences(),
      child: MaterialApp(
        title: 'ezphones',
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: const HeadsetPage(),
      ),
    ),
  );
}

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff174c37),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffa9e9c0) : const Color(0xff174c37),
        onPrimary: dark ? const Color(0xff102d21) : Colors.white,
        surface: dark ? const Color(0xff111b18) : const Color(0xfff4f6f2),
        surfaceContainer: dark ? const Color(0xff1a2924) : Colors.white,
        onSurface: dark ? const Color(0xffe7f1eb) : const Color(0xff172820),
        onSurfaceVariant: dark
            ? const Color(0xffadc4b7)
            : const Color(0xff495f53),
        outline: dark ? const Color(0xff60796b) : const Color(0xffafbfB5),
        secondaryContainer: dark
            ? const Color(0xff254434)
            : const Color(0xffd6efde),
        error: dark ? const Color(0xffffb4ab) : const Color(0xff962d2a),
      );
  return ThemeData(useMaterial3: true, colorScheme: scheme);
}
