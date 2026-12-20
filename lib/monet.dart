part of 'main.dart';

// Each Android system palette contains tones 0,10,50,100,...,1000.
ColorScheme resolvePalette(
  Brightness mode,
  bool high,
  List<int>? colors, [
  int hue = 0,
]) {
  final d = mode == Brightness.dark;
  final base = schemes[4 * hue + (d ? 2 : 0) + (high ? 1 : 0)];
  if (colors == null || colors.length != 65) return base;
  Color tone(int group, int shade) {
    final ix = switch (shade) {
      0 => 0,
      10 => 1,
      50 => 2,
      _ => 2 + shade ~/ 100,
    };
    return Color(colors[group * 13 + ix].toUnsigned(32));
  }

  Color role(int group, int light, int dark) => tone(group, d ? dark : light);
  Color accent(int g) => high ? role(g, 900, 50) : role(g, 600, 200);
  Color onAccent(int g) => high ? role(g, 0, 1000) : role(g, 0, 800);
  Color fill(int g) => high ? role(g, 50, 900) : role(g, 100, 700);
  Color onFill(int g) => high ? role(g, 1000, 0) : role(g, 900, 50);
  Color surface(int l, int r) => role(3, l, r);
  // Android 12 only publishes coarse dark neutral steps. Resolve the
  // intermediate container tones in the theme, never in the widget tree.
  Color between(int a, int b, double n) =>
      Color.lerp(tone(3, a), tone(3, b), n)!;
  final scheme = base.copyWith(
    primary: accent(0),
    onPrimary: onAccent(0),
    primaryContainer: fill(0),
    onPrimaryContainer: onFill(0),
    secondary: accent(1),
    onSecondary: onAccent(1),
    secondaryContainer: fill(1),
    onSecondaryContainer: onFill(1),
    tertiary: accent(2),
    onTertiary: onAccent(2),
    tertiaryContainer: fill(2),
    onTertiaryContainer: onFill(2),
    primaryFixed: tone(0, 100),
    primaryFixedDim: tone(0, 200),
    onPrimaryFixed: tone(0, 900),
    onPrimaryFixedVariant: tone(0, 700),
    secondaryFixed: tone(1, 100),
    secondaryFixedDim: tone(1, 200),
    onSecondaryFixed: tone(1, 900),
    onSecondaryFixedVariant: tone(1, 700),
    tertiaryFixed: tone(2, 100),
    tertiaryFixedDim: tone(2, 200),
    onTertiaryFixed: tone(2, 900),
    onTertiaryFixedVariant: tone(2, 700),
    surface: high
        ? surface(0, 1000)
        : d
        ? between(1000, 900, .65)
        : surface(10, 900),
    surfaceBright: surface(10, 800),
    surfaceDim: surface(100, 1000),
    surfaceContainerLowest: surface(0, 1000),
    surfaceContainerLow: d ? between(1000, 900, .9) : between(10, 50, .6),
    surfaceContainer: surface(50, 900),
    surfaceContainerHigh: d ? between(900, 800, .55) : between(50, 100, .55),
    surfaceContainerHighest: surface(100, 800),
    onSurface: high ? surface(1000, 0) : surface(900, 100),
    onSurfaceVariant: high ? role(4, 900, 10) : role(4, 700, 200),
    outline: high ? role(4, 800, 100) : role(4, 600, 300),
    outlineVariant: high ? role(4, 700, 200) : role(4, 300, 700),
    inverseSurface: surface(800, 100),
    onInverseSurface: surface(50, 900),
    inversePrimary: role(0, 200, 700),
    surfaceTint: accent(0),
  );
  for (final (ink, paper) in [
    (scheme.onPrimary, scheme.primary),
    (scheme.onPrimaryContainer, scheme.primaryContainer),
    (scheme.onSecondaryContainer, scheme.secondaryContainer),
    (scheme.onSurface, scheme.surface),
    (scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
    (scheme.onTertiary, scheme.tertiary),
  ]) {
    final a = ink.computeLuminance(), b = paper.computeLuminance();
    if ((math.max(a, b) + .05) / (math.min(a, b) + .05) < 4.5) return base;
  }
  return scheme;
}

class QingApp extends StatefulWidget {
  const QingApp({super.key});
  @override
  State<QingApp> createState() => _QingAppState();
}

class _QingAppState extends State<QingApp> with WidgetsBindingObserver {
  List<int>? tones;
  Options opts = const Options();
  bool get enabled => opts.monet;
  void patch(String key, Object value) => refresh({key: value});
  int sequence = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void didChangePlatformBrightness() => refresh();
  Future<void> refresh([Map<String, Object>? desired]) async {
    final seq = ++sequence;
    try {
      final info = await native<Map>('palette', desired);
      if (info == null || !mounted || sequence != seq) return;
      setState(() {
        opts = Options(Map<String, dynamic>.from(info['options'] ?? {}));
        tones = (info['tones'] as List?)?.cast<int>();
      });
    } on PlatformException {
      if (mounted && sequence == seq) setState(() => tones = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = enabled ? tones : null;
    return _PaletteScope(
      state: this,
      revision: sequence,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: '轻账',
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        themeMode: ThemeMode.values[opts.mode],
        theme: theme(Brightness.light, false, active, opts.hue),
        darkTheme: theme(Brightness.dark, false, active, opts.hue),
        highContrastTheme: theme(Brightness.light, true, active, opts.hue),
        highContrastDarkTheme: theme(Brightness.dark, true, active, opts.hue),
        themeAnimationDuration: Duration.zero,
        home: const Ledger(),
      ),
    );
  }
}

class _PaletteScope extends InheritedWidget {
  const _PaletteScope({
    required this.state,
    required this.revision,
    required super.child,
  });
  final _QingAppState state;
  final int revision;
  @override
  bool updateShouldNotify(_PaletteScope old) => revision != old.revision;
}

class PaletteSwitch extends StatelessWidget {
  const PaletteSwitch({super.key});
  @override
  Widget build(BuildContext context) {
    final state = context
        .dependOnInheritedWidgetOfExactType<_PaletteScope>()
        ?.state;
    final ok = state?.tones?.length == 65;
    return SwitchListTile(
      secondary: const Icon(Icons.palette_outlined),
      title: const Text('莫奈取色'),
      subtitle: Text(
        !ok
            ? '需要 Android 12 系统色板'
            : state!.enabled
            ? '跟随系统配色'
            : themeNames[state.opts.hue],
      ),
      value: ok && state!.enabled,
      onChanged: ok ? (v) => state!.patch('monet', v) : null,
    );
  }
}
