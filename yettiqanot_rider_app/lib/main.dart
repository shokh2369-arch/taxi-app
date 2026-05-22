import 'dart:async';
import 'dart:math' show Random;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

import 'l10n/app_localizations.dart';
import 'config/api_config.dart';
import 'services/location_service.dart';
import 'services/reverse_geocoding_service.dart';
import 'services/routing_service.dart';
import 'map/app_osm_tile_layer.dart';
import 'map/map_options_config.dart';
import 'map/map_premium_theme.dart';
import 'map/minimal_map_attribution.dart';
import 'map/premium_map_widgets.dart';
import 'map/pulsing_user_location_marker.dart';
import 'map/map_tile_cache.dart';
import 'services/map_center_prefs.dart';
import 'map/map_marker_sizes.dart';
import 'map/rider_pickup_pin_marker.dart';
import 'screens/active_trip_screen.dart';
import 'screens/destination_search_screen.dart';
import 'screens/trip_finished_price_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/rider_news_feed_screen.dart';
import 'screens/rider_notifications_screen.dart';
import 'screens/trip_history_detail_screen.dart';
import 'widgets/transparent_logo.dart';
import 'repositories/trip_history_repository.dart';
import 'services/app_foreground.dart';
import 'services/in_app_notification_store.dart';
import 'services/rider_api_service.dart';
import 'services/trip_local_notifications.dart';
import 'widgets/press_scale.dart';

DestinationSearchScreen buildDestinationSearchScreen({
  required String pickupAddress,
  required LatLng pickupLatLng,
}) {
  return DestinationSearchScreen(
    pickupAddress: pickupAddress,
    pickupLatLng: pickupLatLng,
    onOpenMapPicker: (ctx, initial) => Navigator.of(ctx).push<PickedPlace>(
      MaterialPageRoute(
        builder: (_) => DestinationMapPickerScreen(initialCenter: initial),
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kDebugMode) {
    debugPrint(
      'YETTIQANOT_API_BASE=${ApiConfig.baseUrl} '
      '(configured=${ApiConfig.isConfigured})',
    );
  }

  // Request the highest refresh rate on supported Android devices.
  // (On 60Hz screens this has no effect; the max FPS is the screen Hz.)
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (_) {
      // Ignore: some devices/ROMs don’t expose this.
    }
  }

  await MapTileCache.warmUp();

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  static const _prefLocaleKey = 'app_locale';
  static const _prefPhoneKey = 'rider_phone_e164';
  static const _prefNameKey = 'rider_name';
  static const _prefSurnameKey = 'rider_surname';
  static const _prefBirthdayKey = 'rider_birthday';
  static const _prefThemeKey = 'app_theme';

  Locale? _locale;
  String? _phoneE164;
  String? _name;
  String? _surname;
  String? _birthdayYmd;
  ThemeMode _themeMode = ThemeMode.light;
  bool _ready = false;
  SharedPreferences? _prefs;
  RiderApiService? _riderApi;
  InAppNotificationStore? _inAppNotificationStore;
  bool _riderSessionOk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppForeground.set(true);
    _init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Foreground = the app is visible and interactive.
    // Everything else is treated as background for notification gating.
    final fg = state == AppLifecycleState.resumed;
    AppForeground.set(fg);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _riderApi = RiderApiService(prefs);
    _inAppNotificationStore = InAppNotificationStore(prefs);
    final raw = prefs.getString(_prefLocaleKey);
    if (raw != null && raw.isNotEmpty) {
      final parts = raw.split('_');
      if (parts.isNotEmpty) {
        _locale = parts.length == 1
            ? Locale(parts[0])
            : Locale(parts[0], parts[1]);
      }
    }
    _phoneE164 = prefs.getString(_prefPhoneKey);
    _name = prefs.getString(_prefNameKey);
    _surname = prefs.getString(_prefSurnameKey);
    _birthdayYmd = prefs.getString(_prefBirthdayKey);
    final themeRaw = prefs.getString(_prefThemeKey);
    if (themeRaw == 'dark') _themeMode = ThemeMode.dark;

    final profileComplete =
        _name != null &&
        _name!.trim().isNotEmpty &&
        _phoneE164 != null &&
        _phoneE164!.isNotEmpty;
    if (profileComplete) {
      _riderSessionOk = await _riderApi!.restoreSessionIfNeeded();
    }

    if (mounted) setState(() => _ready = true);
  }

  Future<void> _setLocale(Locale locale) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = locale.countryCode == null
        ? locale.languageCode
        : '${locale.languageCode}_${locale.countryCode}';
    await prefs.setString(_prefLocaleKey, raw);
    if (mounted) setState(() => _locale = locale);
  }

  Future<void> _setPhoneE164(String phone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefPhoneKey, phone);
    if (mounted) setState(() => _phoneE164 = phone);
  }

  Future<void> _setName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefNameKey, name);
    if (mounted) setState(() => _name = name);
  }

  String _riderDisplayName() {
    final a = _name?.trim() ?? '';
    final b = _surname?.trim() ?? '';
    final t = '$a $b'.trim();
    return t.isEmpty ? '—' : t;
  }

  Future<void> _updateRiderProfile({
    required String name,
    required String surname,
    String? birthdayYmd,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final n = name.trim();
    await prefs.setString(_prefNameKey, n);
    final sn = surname.trim();
    if (sn.isEmpty) {
      await prefs.remove(_prefSurnameKey);
    } else {
      await prefs.setString(_prefSurnameKey, sn);
    }
    final bd = birthdayYmd?.trim();
    if (bd == null || bd.isEmpty) {
      await prefs.remove(_prefBirthdayKey);
    } else {
      await prefs.setString(_prefBirthdayKey, bd);
    }
    if (!mounted) return;
    setState(() {
      _name = n;
      _surname = sn.isEmpty ? null : sn;
      _birthdayYmd = (bd == null || bd.isEmpty) ? null : bd;
    });
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefThemeKey,
      mode == ThemeMode.dark ? 'dark' : 'light',
    );
    if (mounted) setState(() => _themeMode = mode);
  }

  Future<void> _onRiderSignedOut() async {
    await _riderApi?.clearTokens();
    if (mounted) setState(() => _riderSessionOk = false);
  }

  /// Return from OTP screen to re-enter phone (keeps name / profile fields).
  Future<void> _onChangePhoneNumber() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.remove(_prefPhoneKey);
    if (!mounted) return;
    setState(() {
      _phoneE164 = null;
      _riderSessionOk = false;
    });
  }

  /// Full sign-out: clear stored phone/profile so the app returns to number + name entry.
  Future<void> _onRiderLoggedOut() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.remove(_prefPhoneKey);
    await prefs.remove(_prefNameKey);
    await prefs.remove(_prefSurnameKey);
    await prefs.remove(_prefBirthdayKey);
    await _inAppNotificationStore?.clear();
    if (!mounted) return;
    setState(() {
      _riderSessionOk = false;
      _phoneE164 = null;
      _name = null;
      _surname = null;
      _birthdayYmd = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready ||
        _prefs == null ||
        _riderApi == null ||
        _inAppNotificationStore == null) {
      return const MaterialApp(home: SizedBox.shrink());
    }

    final locale = _locale;
    final profileComplete =
        _name != null &&
        _name!.trim().isNotEmpty &&
        _phoneE164 != null &&
        _phoneE164!.isNotEmpty;

    Widget homeChild;
    if (locale == null) {
      homeChild = LanguageScreen(onSelected: _setLocale);
    } else if (!profileComplete) {
      homeChild = RiderProfileScreen(
        initialName: _name,
        initialPhoneE164: _phoneE164,
        onSaved: ({required String name, required String phoneE164}) async {
          await _setName(name);
          await _setPhoneE164(phoneE164);
          if (!mounted) return;
          final ok = await _riderApi!.restoreSessionIfNeeded();
          if (mounted) {
            setState(() => _riderSessionOk = ok);
          }
        },
      );
    } else if (!_riderSessionOk) {
      homeChild = RiderAuthScreen(
        riderApi: _riderApi!,
        phoneE164: _phoneE164!,
        onSignedIn: () {
          // Ask notification permission right after a successful login.
          // (Android 13+ requires runtime permission; iOS also prompts here.)
          unawaited(TripLocalNotifications.requestPermissions());
          if (mounted) setState(() => _riderSessionOk = true);
        },
      );
    } else {
      homeChild = LocationGate(
        riderName: _riderDisplayName(),
        riderPhoneE164: _phoneE164!,
      );
    }

    return _AppSettingsScope(
      locale: locale ?? const Locale('uz'),
      themeMode: _themeMode,
      setLocale: _setLocale,
      setThemeMode: _setThemeMode,
      riderApi: _riderApi!,
      inAppNotificationStore: _inAppNotificationStore!,
      onRiderSignedOut: _onRiderSignedOut,
      onRiderLoggedOut: _onRiderLoggedOut,
      onChangePhoneNumber: _onChangePhoneNumber,
      riderDisplayName: profileComplete ? _riderDisplayName() : (_name ?? ''),
      riderGivenName: _name ?? '',
      riderSurname: _surname ?? '',
      riderPhoneE164: _phoneE164 ?? '',
      riderBirthdayYmd: _birthdayYmd,
      updateRiderProfile: _updateRiderProfile,
      child: MaterialApp(
        title: 'Yettiqanot Rider',
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: MapPremiumTheme.mapBackgroundLight,
          colorScheme: ColorScheme.light(
            primary: MapPremiumTheme.accent,
            onPrimary: MapPremiumTheme.textPrimary,
            surface: MapPremiumTheme.cardLight,
            onSurface: MapPremiumTheme.textPrimary,
          ),
          textTheme: const TextTheme(
            bodyLarge: TextStyle(color: MapPremiumTheme.textPrimary),
            bodyMedium: TextStyle(color: MapPremiumTheme.textPrimary),
            titleMedium: TextStyle(
              color: MapPremiumTheme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: MapPremiumTheme.accent,
              foregroundColor: MapPremiumTheme.textPrimary,
            ),
          ),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: MapPremiumTheme.mapBackgroundDark,
          colorScheme: ColorScheme.dark(
            primary: MapPremiumTheme.accent,
            onPrimary: MapPremiumTheme.textPrimary,
            surface: MapPremiumTheme.cardDark,
            onSurface: Colors.white,
          ),
        ),
        themeMode: _themeMode,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: LocationPromptOnOpen(child: homeChild),
      ),
    );
  }
}

class _AppSettingsScope extends InheritedWidget {
  const _AppSettingsScope({
    required super.child,
    required this.locale,
    required this.themeMode,
    required this.setLocale,
    required this.setThemeMode,
    required this.riderApi,
    required this.inAppNotificationStore,
    required this.onRiderSignedOut,
    required this.onRiderLoggedOut,
    required this.onChangePhoneNumber,
    required this.riderDisplayName,
    required this.riderGivenName,
    required this.riderSurname,
    required this.riderPhoneE164,
    required this.riderBirthdayYmd,
    required this.updateRiderProfile,
  });

  final Locale locale;
  final ThemeMode themeMode;
  final Future<void> Function(Locale) setLocale;
  final Future<void> Function(ThemeMode) setThemeMode;
  final RiderApiService riderApi;
  final InAppNotificationStore inAppNotificationStore;
  final Future<void> Function() onRiderSignedOut;
  final Future<void> Function() onRiderLoggedOut;
  final Future<void> Function() onChangePhoneNumber;
  final String riderDisplayName;
  final String riderGivenName;
  final String riderSurname;
  final String riderPhoneE164;
  final String? riderBirthdayYmd;
  final Future<void> Function({
    required String name,
    required String surname,
    String? birthdayYmd,
  })
  updateRiderProfile;

  static _AppSettingsScope of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_AppSettingsScope>();
    assert(scope != null, '_AppSettingsScope not found');
    return scope!;
  }

  @override
  bool updateShouldNotify(_AppSettingsScope oldWidget) {
    return locale != oldWidget.locale ||
        themeMode != oldWidget.themeMode ||
        riderApi != oldWidget.riderApi ||
        riderDisplayName != oldWidget.riderDisplayName ||
        riderGivenName != oldWidget.riderGivenName ||
        riderSurname != oldWidget.riderSurname ||
        riderPhoneE164 != oldWidget.riderPhoneE164 ||
        riderBirthdayYmd != oldWidget.riderBirthdayYmd;
  }
}

class LocationPromptOnOpen extends StatefulWidget {
  const LocationPromptOnOpen({super.key, required this.child});

  final Widget child;

  @override
  State<LocationPromptOnOpen> createState() => _LocationPromptOnOpenState();
}

class _LocationPromptOnOpenState extends State<LocationPromptOnOpen> {
  bool _requestedOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestedOnce) return;
    _requestedOnce = true;
    _requestLocationPrompt();
  }

  Future<void> _requestLocationPrompt() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {
      // Ignore: gate screen will handle error states if/when user reaches it.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key, required this.onSelected});

  final Future<void> Function(Locale) onSelected;

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  Locale _selected = const Locale('uz');
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    // Preview translations based on the currently selected locale.
    return Localizations.override(
      context: context,
      locale: _selected,
      child: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);

          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const TransparentAppLogo(height: 110),
                        const SizedBox(height: 20),
                        Text(
                          l10n.t('chooseLanguage'),
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        _LangTile(
                          selected: _selected == const Locale('uz'),
                          title: "O'zbekcha (Lotin)",
                          onTap: () =>
                              setState(() => _selected = const Locale('uz')),
                        ),
                        const SizedBox(height: 10),
                        _LangTile(
                          selected: _selected == const Locale('uz', 'Cyrl'),
                          title: 'Ўзбекча (Кирилл)',
                          onTap: () => setState(
                            () => _selected = const Locale('uz', 'Cyrl'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _LangTile(
                          selected: _selected == const Locale('ru'),
                          title: 'Русский',
                          onTap: () =>
                              setState(() => _selected = const Locale('ru')),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: _saving
                                ? null
                                : () async {
                                    setState(() => _saving = true);
                                    await widget.onSelected(_selected);
                                    if (mounted) {
                                      setState(() => _saving = false);
                                    }
                                  },
                            child: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(l10n.t('continue')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LangTile extends StatelessWidget {
  const _LangTile({
    required this.selected,
    required this.title,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.10)
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? theme.colorScheme.primary : theme.hintColor,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            ],
          ),
        ),
      ),
    );
  }
}

class RiderProfileScreen extends StatefulWidget {
  const RiderProfileScreen({
    super.key,
    required this.onSaved,
    this.initialName,
    this.initialPhoneE164,
  });

  final Future<void> Function({required String name, required String phoneE164})
  onSaved;
  final String? initialName;
  final String? initialPhoneE164;

  @override
  State<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends State<RiderProfileScreen> {
  static const _countryCode = '+998';
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _saving = false;
  bool _showNameError = false;
  bool _showPhoneError = false;

  String get _digits => _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
  String get _name => _nameController.text.trim();

  bool get _valid => _digits.length == 9 && _name.isNotEmpty;

  String _formatHint(String digits) {
    // Formats 9 digits as "XX XXX XX XX"
    final d = digits.padRight(9);
    final a = d.substring(0, 2).trimRight();
    final b = d.substring(2, 5).trimRight();
    final c = d.substring(5, 7).trimRight();
    final e = d.substring(7, 9).trimRight();
    return [a, b, c, e].where((x) => x.isNotEmpty).join(' ');
  }

  @override
  void initState() {
    super.initState();
    final initialName = widget.initialName;
    if (initialName != null && initialName.trim().isNotEmpty) {
      _nameController.text = initialName;
    }
    final initialPhone = widget.initialPhoneE164;
    if (initialPhone != null && initialPhone.isNotEmpty) {
      _phoneController.text = initialPhone.startsWith(_countryCode)
          ? initialPhone.substring(_countryCode.length)
          : initialPhone;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final digits = _digits;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('enterNameTitle'),
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('enterPhoneSubtitle'),
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_showNameError) {
                        setState(() => _showNameError = false);
                      }
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      hintText: l10n.t('nameHint'),
                      errorText: _showNameError ? l10n.t('nameRequired') : null,
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _countryCode,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(9),
                          ],
                          onChanged: (_) {
                            if (_showPhoneError) {
                              setState(() => _showPhoneError = false);
                            }
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            hintText: l10n.t('phoneHint'),
                            errorText: _showPhoneError
                                ? l10n.t('phoneRequired')
                                : null,
                            filled: true,
                            fillColor:
                                theme.colorScheme.surfaceContainerHighest,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: _saving
                          ? null
                          : () async {
                              if (!_valid) {
                                setState(() {
                                  _showNameError = _name.isEmpty;
                                  _showPhoneError = _digits.length != 9;
                                });
                                return;
                              }
                              setState(() => _saving = true);
                              final e164 = '$_countryCode$digits';
                              await widget.onSaved(
                                name: _name,
                                phoneE164: e164,
                              );
                              if (mounted) setState(() => _saving = false);
                            },
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.t('next')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatHint(digits),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RiderAuthScreen extends StatefulWidget {
  const RiderAuthScreen({
    super.key,
    required this.riderApi,
    required this.phoneE164,
    required this.onSignedIn,
  });

  final RiderApiService riderApi;
  final String phoneE164;
  final VoidCallback onSignedIn;

  @override
  State<RiderAuthScreen> createState() => _RiderAuthScreenState();
}

class _RiderAuthScreenState extends State<RiderAuthScreen> {
  static const String _riderBotUrl = 'https://t.me/YettiQanot_taxibot';
  static const int _otpLength = 4;

  final _codeController = TextEditingController();
  final _pinController = TextEditingController();
  final _pinFocusNode = FocusNode();
  bool _busy = false;
  bool _sent = false;

  /// Ensures we only auto-call `request-code` once when this screen opens.
  bool _autoRequestScheduled = false;
  String? _error;

  /// Optional secondary action surfaced under the error message
  /// (e.g. "Open bot" when `telegram_not_linked`).
  String? _errorActionLabel;
  VoidCallback? _errorAction;

  /// Server told us to back off (`429 code_recently_sent`); the resend button
  /// stays disabled until the countdown reaches zero.
  int _retrySecondsLeft = 0;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoRequestScheduled) return;
      _autoRequestScheduled = true;
      unawaited(_sendCode(autoTriggered: true));
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _codeController.dispose();
    _pinController.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  void _syncPinToCodeController() {
    final digits = _pinController.text.replaceAll(RegExp(r'[^0-9]'), '');
    final take = digits.length > _otpLength
        ? digits.substring(0, _otpLength)
        : digits;
    if (_pinController.text != take) {
      _pinController.value = TextEditingValue(
        text: take,
        selection: TextSelection.collapsed(offset: take.length),
      );
    }
    if (_codeController.text != take) {
      _codeController.text = take;
    }
  }

  void _clearOtp() {
    _pinController.clear();
    _syncPinToCodeController();
  }

  void _setError(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
      _errorActionLabel = actionLabel;
      _errorAction = onAction;
    });
  }

  void _clearError() {
    if (_error == null && _errorAction == null) return;
    setState(() {
      _error = null;
      _errorActionLabel = null;
      _errorAction = null;
    });
  }

  Future<void> _openRiderBot() async {
    try {
      await launchUrl(
        Uri.parse(_riderBotUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Best-effort; if Telegram isn't installed the user can copy the link.
    }
  }

  void _startRetryCountdown(int seconds) {
    _retryTimer?.cancel();
    if (seconds <= 0) {
      setState(() => _retrySecondsLeft = 0);
      return;
    }
    setState(() => _retrySecondsLeft = seconds);
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _retrySecondsLeft = _retrySecondsLeft - 1;
        if (_retrySecondsLeft <= 0) {
          _retrySecondsLeft = 0;
          t.cancel();
        }
      });
    });
  }

  /// Pretty fallback messages when the backend sent no JSON envelope.
  String _fallbackMessageFor(RiderApiException e, AppLocalizations l10n) {
    switch (e.code) {
      case 'timeout':
        return l10n.t('loginErrTimeout');
      case 'network':
        return l10n.t('loginErrNetwork');
      case 'api_not_configured':
        return l10n.t('apiNotConfigured');
      default:
        return e.message;
    }
  }

  /// Maps an auth error to `(message, optional action label, optional action).`
  /// For backend-driven codes the message comes from `error.message` directly,
  /// per the contract in the brief; we only attach extra UI affordances.
  ({String message, String? actionLabel, VoidCallback? action})
  _resolveAuthError(RiderApiException e, AppLocalizations l10n) {
    final msg = _fallbackMessageFor(e, l10n);
    switch (e.code) {
      case 'telegram_not_linked':
      case 'bot_blocked':
        return (
          message: msg,
          actionLabel: l10n.t('loginOpenBot'),
          action: _openRiderBot,
        );
      default:
        return (message: msg, actionLabel: null, action: null);
    }
  }

  Future<void> _sendCode({bool autoTriggered = false}) async {
    final l10n = AppLocalizations.of(context);
    if (kDebugMode) {
      debugPrint(
        autoTriggered
            ? 'LOGIN_AUTO_REQUEST phone=${widget.phoneE164}'
            : 'LOGIN_BUTTON_TAPPED phone=${widget.phoneE164}',
      );
    }
    if (!ApiConfig.isConfigured) {
      _setError(l10n.t('apiNotConfigured'));
      return;
    }
    if (_retrySecondsLeft > 0) return;
    setState(() {
      _busy = true;
      _error = null;
      _errorActionLabel = null;
      _errorAction = null;
    });
    if (kDebugMode) {
      debugPrint(
        'LOGIN_HTTP_SENT path=/v1/rider/auth/request-code base=${ApiConfig.baseUrl}',
      );
    }
    try {
      await widget.riderApi.requestCode(widget.phoneE164);
      if (!mounted) return;
      if (kDebugMode) {
        debugPrint('LOGIN_HTTP_DONE path=/v1/rider/auth/request-code ok=true');
      }
      setState(() {
        _sent = true;
        _busy = false;
      });
    } on RiderApiException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'LOGIN_HTTP_ERR path=/v1/rider/auth/request-code '
          'code=${e.code} status=${e.statusCode} retryAfter=${e.retryAfterSeconds} '
          'msg=${e.message}',
        );
      }
      if (e.code == 'code_recently_sent') {
        final wait = e.retryAfterSeconds ?? 60;
        _startRetryCountdown(wait);
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = null;
          _errorActionLabel = null;
          _errorAction = null;
        });
        return;
      }
      final mapped = _resolveAuthError(e, l10n);
      _setError(
        mapped.message,
        actionLabel: mapped.actionLabel,
        onAction: mapped.action,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'LOGIN_HTTP_ERR path=/v1/rider/auth/request-code unknown=$e',
        );
      }
      _setError(e.toString());
    }
  }

  Future<void> _verify() async {
    final l10n = AppLocalizations.of(context);
    if (!ApiConfig.isConfigured) {
      _setError(l10n.t('apiNotConfigured'));
      return;
    }
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      _setError(l10n.t('otpRequired'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _errorActionLabel = null;
      _errorAction = null;
    });
    if (kDebugMode) {
      debugPrint(
        'LOGIN_HTTP_SENT path=/v1/rider/auth/verify-code base=${ApiConfig.baseUrl}',
      );
    }
    try {
      await widget.riderApi.verifyCode(widget.phoneE164, code);
      if (!mounted) return;
      if (kDebugMode) {
        debugPrint('LOGIN_HTTP_DONE path=/v1/rider/auth/verify-code ok=true');
      }
      setState(() => _busy = false);
      widget.onSignedIn();
    } on RiderApiException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'LOGIN_HTTP_ERR path=/v1/rider/auth/verify-code '
          'code=${e.code} status=${e.statusCode} msg=${e.message}',
        );
      }
      // `too_many_attempts` invalidates the code on the server — fall back to
      // the request screen so the rider asks for a new one.
      if (e.code == 'too_many_attempts') {
        if (!mounted) return;
        _codeController.clear();
        _clearOtp();
        setState(() => _sent = false);
      }
      _setError(_fallbackMessageFor(e, l10n));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LOGIN_HTTP_ERR path=/v1/rider/auth/verify-code unknown=$e');
      }
      _setError(e.toString());
    }
  }

  String? _otpFieldErrorText(AppLocalizations l10n) {
    if (_error != null) return _error;
    if (_retrySecondsLeft > 0 && !_sent) {
      return l10n.t('loginRetryIn').replaceAll('{n}', '$_retrySecondsLeft');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('otpTitle')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.t('back'),
          onPressed: () async {
            await _AppSettingsScope.of(context).onChangePhoneNumber();
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!ApiConfig.isConfigured) ...[
                    Text(
                      l10n.t('apiNotConfigured'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    l10n.t('otpSubtitle'),
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.phoneE164,
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Keep the keyboard stable by using a single focused input,
                      // and render the PIN boxes purely as a visual display.
                      SizedBox(
                        height: 1,
                        child: Opacity(
                          opacity: 0.0,
                          child: TextField(
                            focusNode: _pinFocusNode,
                            controller: _pinController,
                            enabled: !_busy,
                            autofocus: true,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(_otpLength),
                            ],
                            onChanged: (_) {
                              if (_error != null) _clearError();
                              _syncPinToCodeController();
                            },
                            onSubmitted: (_) => _verify(),
                          ),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: Listenable.merge([_pinController, _pinFocusNode]),
                        builder: (context, _) {
                          final digits = _pinController.text;
                          final hasFocus = _pinFocusNode.hasFocus;
                          final activeIndex = digits.length >= _otpLength
                              ? _otpLength - 1
                              : digits.length;

                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(_otpLength, (i) {
                              final ch = i < digits.length ? digits[i] : '';
                              final isActive = hasFocus && i == activeIndex;
                              final borderColor = isActive
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant;

                              return Padding(
                                padding: EdgeInsets.only(
                                  right: i == _otpLength - 1 ? 0 : 12,
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () {
                                    _pinFocusNode.requestFocus();
                                    _pinController.selection =
                                        TextSelection.collapsed(
                                      offset: _pinController.text.length,
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 120),
                                    width: 62,
                                    height: 62,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme
                                          .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: borderColor,
                                        width: isActive ? 2 : 1,
                                      ),
                                    ),
                                    child: Text(
                                      ch,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      if (_otpFieldErrorText(l10n) != null)
                        Text(
                          _otpFieldErrorText(l10n)!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                    ],
                  ),
                  if (_errorActionLabel != null && _errorAction != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _errorAction,
                        icon: const Icon(Icons.send, size: 18),
                        label: Text(_errorActionLabel!),
                      ),
                    ),
                  ],
                  const Spacer(),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: _busy || (!_sent && _retrySecondsLeft > 0)
                          ? null
                          : (_sent ? _verify : _sendCode),
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _sent
                                  ? l10n.t('otpVerify')
                                  : (_retrySecondsLeft > 0
                                        ? l10n
                                              .t('loginRetryIn')
                                              .replaceAll(
                                                '{n}',
                                                '$_retrySecondsLeft',
                                              )
                                        : l10n.t('otpSendCode')),
                            ),
                    ),
                  ),
                  if (_sent) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: (_busy || _retrySecondsLeft > 0)
                          ? null
                          : _sendCode,
                      child: Text(
                        _retrySecondsLeft > 0
                            ? l10n
                                  .t('loginRetryIn')
                                  .replaceAll('{n}', '$_retrySecondsLeft')
                            : l10n.t('otpResend'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LocationGate extends StatefulWidget {
  const LocationGate({
    super.key,
    required this.riderName,
    required this.riderPhoneE164,
  });

  final String riderName;
  final String riderPhoneE164;

  @override
  State<LocationGate> createState() => _LocationGateState();
}

class _LocationGateState extends State<LocationGate> {
  bool _loading = true;
  LocationPermission? _permission;
  bool? _serviceEnabled;
  String? _error;

  @override
  void initState() {
    super.initState();
    _requestOnOpen();
  }

  Future<void> _requestOnOpen() async {
    _error = null;

    try {
      final permission = await Geolocator.checkPermission();
      final alreadyGranted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;

      if (alreadyGranted) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!mounted) return;
        setState(() {
          _loading = false;
          _serviceEnabled = serviceEnabled;
          _permission = permission;
        });
        return;
      }

      if (!mounted) return;
      setState(() => _loading = true);

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;
      setState(() {
        _serviceEnabled = serviceEnabled;
        _permission = permission;
      });

      if (!serviceEnabled) {
        return;
      }

      if (permission == LocationPermission.denied) {
        final requested = await Geolocator.requestPermission();
        if (!mounted) return;
        setState(() => _permission = requested);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  bool get _granted {
    final p = _permission;
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }

  bool get _deniedForever => _permission == LocationPermission.deniedForever;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_loading) {
      return _FullScreenScaffold(
        title: l10n.t('locationChecking'),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return _FullScreenScaffold(
        title: 'Something went wrong',
        body: _CenteredCard(
          icon: Icons.error_outline,
          title: 'Couldn’t check location permission',
          subtitle: _error!,
          primaryActionText: 'Try again',
          onPrimaryAction: _requestOnOpen,
        ),
      );
    }

    if (_granted) {
      return HomeScreen(
        riderName: widget.riderName,
        riderPhoneE164: widget.riderPhoneE164,
      );
    }

    if (_serviceEnabled == false) {
      return _FullScreenScaffold(
        title: l10n.t('serviceOffTitle'),
        body: _CenteredCard(
          icon: Icons.location_disabled,
          title: l10n.t('serviceOffTitle'),
          subtitle: l10n.t('serviceOffBody'),
          primaryActionText: l10n.t('openSettings'),
          onPrimaryAction: () async {
            await Geolocator.openLocationSettings();
            await _requestOnOpen();
          },
          secondaryActionText: l10n.t('retry'),
          onSecondaryAction: _requestOnOpen,
        ),
      );
    }

    if (_deniedForever) {
      return _FullScreenScaffold(
        title: l10n.t('locationDeniedTitle'),
        body: _CenteredCard(
          icon: Icons.lock_outline,
          title: l10n.t('blockedTitle'),
          subtitle: l10n.t('blockedBody'),
          primaryActionText: l10n.t('openSettings'),
          onPrimaryAction: () async {
            await Geolocator.openAppSettings();
            await _requestOnOpen();
          },
          secondaryActionText: l10n.t('retry'),
          onSecondaryAction: _requestOnOpen,
        ),
      );
    }

    // denied (not forever) — show CTA and retry request.
    return _FullScreenScaffold(
      title: l10n.t('locationDeniedTitle'),
      body: _CenteredCard(
        icon: Icons.my_location,
        title: l10n.t('locationDeniedTitle'),
        subtitle: l10n.t('locationDeniedBody'),
        primaryActionText: l10n.t('allow'),
        onPrimaryAction: _requestOnOpen,
        secondaryActionText: l10n.t('notNow'),
        onSecondaryAction: () {},
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.riderName,
    required this.riderPhoneE164,
  });

  final String riderName;
  final String riderPhoneE164;

  @override
  Widget build(BuildContext context) {
    return PickupMapScreen(
      riderName: riderName,
      riderPhoneE164: riderPhoneE164,
    );
  }
}

class PickupMapScreen extends StatefulWidget {
  const PickupMapScreen({
    super.key,
    required this.riderName,
    required this.riderPhoneE164,
  });

  final String riderName;
  final String riderPhoneE164;

  @override
  State<PickupMapScreen> createState() => _PickupMapScreenState();
}

class _PickupMapScreenState extends State<PickupMapScreen>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final LocationService _locationService = const LocationService();
  final ReverseGeocodingService _reverseGeocodingService =
      ReverseGeocodingService();
  final OsrmRoutingService _routingService = OsrmRoutingService();
  int _routeRevToken = 0;

  LatLng _center = const LatLng(41.311081, 69.240562); // Tashkent fallback
  LatLng _lastValidCenter = const LatLng(41.311081, 69.240562);
  LatLng _defaultPickupCenter = const LatLng(41.311081, 69.240562);
  LatLng? _lastGpsCenter;
  final _RideSheetState _ride = _RideSheetState();
  late final ValueNotifier<int> _rideUiEpoch;
  late final MapOptions _mapOptions;
  Timer? _destinationQuoteDebounce;
  int _destinationQuoteToken = 0;
  String? _rideClientRequestId;
  Timer? _activeTripPollTimer;

  late final ValueNotifier<_PickupUiState> _pickupUi = ValueNotifier(
    const _PickupUiState(),
  );
  int _pickupRevToken = 0;
  bool _navigatingToActiveTrip = false;

  late final AnimationController _pinAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    reverseDuration: const Duration(milliseconds: 170),
  );
  late final Animation<double> _pinLift = CurvedAnimation(
    parent: _pinAnim,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  bool _mapMoving = false;
  String? _acceptLanguage;
  Timer? _pickupGeocodeDebounce;
  AnimationController? _recenterAnim;
  VoidCallback? _recenterTick;

  @override
  void initState() {
    super.initState();
    _rideUiEpoch = ValueNotifier(0);
    _mapOptions = MapOptions(
      initialCenter: _center,
      initialZoom: MapPremiumDefaults.initialZoom,
      minZoom: MapPremiumDefaults.minZoom,
      maxZoom: MapPremiumDefaults.maxZoom,
      backgroundColor: MapPremiumTheme.mapCanvasBackground,
      cameraConstraint: const CameraConstraint.unconstrained(),
      interactionOptions: kAppMapInteractionOptions,
      onPositionChanged: _onMapPositionChanged,
      onMapEvent: _onMapGestureEvent,
    );
    // Restore saved / last-known center first, then refine with GPS in background.
    unawaited(_bootstrapMapCenter());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_tryResumeActiveTrip());
    });
  }

  void _notifyRideUi() {
    if (mounted) {
      _rideUiEpoch.value = _rideUiEpoch.value + 1;
    }
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    final c = camera.center;
    if (!_isValidLatLng(c)) return;
    _center = c;
    _lastValidCenter = c;
    if (hasGesture) {
      _setMapMoving(true);
      if (!_pickupUi.value.pickupIsCustom) {
        _pickupUi.value = _pickupUi.value.copyWith(pickupIsCustom: true);
      }
    }
  }

  void _onMapGestureEvent(MapEvent event) {
    final userDragMove = event is MapEventMove &&
        event.source != MapEventSource.mapController;
    if (event is MapEventMoveStart ||
        event is MapEventRotateStart ||
        event is MapEventFlingAnimationStart ||
        userDragMove ||
        event is MapEventFlingAnimation) {
      _setMapMoving(true);
    }
    if (event is MapEventMoveEnd ||
        event is MapEventRotateEnd ||
        event is MapEventFlingAnimationEnd) {
      _setMapMoving(false);
      _schedulePickupReverseGeocode();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _acceptLanguage = Localizations.localeOf(context).toLanguageTag();
  }

  void _setMapMoving(bool moving) {
    if (_mapMoving == moving) return;
    _mapMoving = moving;
    if (moving) {
      _pinAnim.forward();
    } else {
      _pinAnim.reverse();
    }
  }

  bool _isValidLatLng(LatLng p) {
    final lat = p.latitude;
    final lng = p.longitude;
    if (lat.isNaN || lng.isNaN) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
  }

  String _formatSomInt(int? value) {
    if (value == null) return '—';
    final s = value.abs().toString();
    final out = StringBuffer();
    var count = 0;
    for (var i = s.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) out.write(' ');
      out.write(s[i]);
      count++;
    }
    return out.toString().split('').reversed.join();
  }

  /// Pickup → destination straight-line distance (haversine via latlong2).
  /// Used as an instant fallback while OSRM is loading or if it fails.
  double _haversineMeters(LatLng from, LatLng to) {
    const Distance d = Distance();
    return d.as(LengthUnit.Meter, from, to).toDouble();
  }

  String _formatDistanceMeters(double? meters) {
    if (meters == null || !meters.isFinite || meters < 0) return '—';
    if (meters < 1000) return '${meters.round()} m';
    final km = meters / 1000.0;
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }

  void _resetRideQuote() {
    _destinationQuoteDebounce?.cancel();
    _destinationQuoteDebounce = null;
    _destinationQuoteToken++;
    _ride.quoteBusy = false;
    _ride.pendingRequestId = null;
    _ride.pendingTripId = null;
    _ride.estimateReady = false;
    _ride.serverEstimatedPriceSom = null;
    _ride.distanceMeters = null;
    _ride.routingBusy = false;
    _routeRevToken++;
    _ride.rideBusy = false;
    _ride.waitingForDriver = false;
    _rideClientRequestId = null;
  }

  String _newClientRequestId() {
    final r = Random();
    final a = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final b = r.nextInt(1 << 20).toRadixString(36);
    return 'c$a-$b';
  }

  /// Captures the backend-issued `abuse_blocked` response so the order sheet
  /// can switch to the blocked panel. Source-of-truth is always the server;
  /// we only mirror what the API returned.
  void _applyAbuseBlock(RiderApiException e) {
    _ride.blockedFromRequests = true;
    // Always show the rider-facing "too many cancellations" explanation from
    // app localizations. Backend messages can be generic ("temporarily limited")
    // and may not mention the reason, which confuses users.
    _ride.blockedMessage = null;
    _ride.blockedRetryAfterSeconds = e.retryAfterSeconds;
    _ride.blockedAt = DateTime.now();
    _ride.rideBusy = false;
    _ride.quoteBusy = false;
    _notifyRideUi();
  }

  /// Clears the local blocked flag once the rider successfully creates a
  /// new request after the backend lifts the block.
  void _clearAbuseBlock() {
    if (!_ride.blockedFromRequests) return;
    _ride.blockedFromRequests = false;
    _ride.blockedMessage = null;
    _ride.blockedRetryAfterSeconds = null;
    _ride.blockedAt = null;
    _notifyRideUi();
  }

  /// Re-attempts the last action that triggered an `abuse_blocked` response.
  /// The retry path is just the normal "destination chosen" auto-quote flow,
  /// which calls `POST /v1/rider/requests` and surfaces a fresh server
  /// answer. If the rider is still blocked the panel updates with the new
  /// message/timer; otherwise the standard order flow resumes.
  Future<void> _retryAfterBlock() async {
    if (!mounted) return;
    if (_ride.destination == null) {
      _clearAbuseBlock();
      return;
    }
    // Allow the auto-quote flow to make a fresh attempt against the server.
    _ride.blockedRetryAfterSeconds = null;
    _ride.blockedAt = null;
    _ride.rideBusy = true;
    _notifyRideUi();
    try {
      await _autoPrepareRequestAndQuoteForDestination();
    } finally {
      if (mounted) {
        _ride.rideBusy = false;
        _notifyRideUi();
      }
    }
  }

  Future<void> _stopTripLive() async {
    _activeTripPollTimer?.cancel();
    _activeTripPollTimer = null;
  }

  /// Pull-to-refresh while waiting for driver assignment (same as poll).
  Future<void> _refreshActiveTripWhileWaitingForSheet() async {
    if (!mounted || !_ride.waitingForDriver) return;
    final api = _AppSettingsScope.of(context).riderApi;
    try {
      final raw = await api.getActiveTrip();
      if (!mounted || !_ride.waitingForDriver) return;
      final assign = RiderApiService.parseActiveTripAssignment(raw);
      if (assign.tripId != null && assign.tripId!.isNotEmpty) {
        await _openActiveTrip(assign.tripId!);
      }
    } catch (_) {}
  }

  /// Polls `GET /v1/rider/trips/active` until a trip id exists, then opens [ActiveTripScreen].
  /// Faster interval for the first ~minute after confirm, then slows down. Does not assume
  /// a trip in the confirm response. Stops on terminal assignment payload or max duration.
  Future<void> _startWatchingForTripAfterConfirm() async {
    await _stopTripLive();
    if (!mounted) return;
    final api = _AppSettingsScope.of(context).riderApi;
    var tries = 0;
    var loggedNullOnce = false;
    const maxTries = 100;

    Future<void> tick() async {
      if (!mounted || tries >= maxTries || _navigatingToActiveTrip) {
        _activeTripPollTimer?.cancel();
        _activeTripPollTimer = null;
        if (mounted &&
            tries >= maxTries &&
            _ride.waitingForDriver &&
            !_navigatingToActiveTrip) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.t('orderWaitForDriverTimeout'))),
          );
        }
        return;
      }
      if (!_ride.waitingForDriver) {
        _activeTripPollTimer?.cancel();
        _activeTripPollTimer = null;
        return;
      }

      tries++;
      try {
        final raw = await api.getActiveTrip();
        if (!mounted) return;
        if (!_ride.waitingForDriver) return;

        final assign = RiderApiService.parseActiveTripAssignment(raw);
        if (assign.tripId != null && assign.tripId!.isNotEmpty) {
          _activeTripPollTimer?.cancel();
          _activeTripPollTimer = null;
          await _openActiveTrip(assign.tripId!);
          return;
        }
        if (assign.assignmentEnded) {
          _activeTripPollTimer?.cancel();
          _activeTripPollTimer = null;
          if (mounted) {
            final l10n = AppLocalizations.of(context);
            _ride.waitingForDriver = false;
            _ride.pendingTripId = null;
            _ride.pendingRequestId = null;
            _ride.estimateReady = false;
            _ride.serverEstimatedPriceSom = null;
            _notifyRideUi();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.t('orderAssignmentEnded'))),
            );
          }
          return;
        }

        if (kDebugMode && !loggedNullOnce) {
          loggedNullOnce = true;
          debugPrint(
            '[RiderApi] GET /v1/rider/trips/active: trip is null; keys=${raw.keys.toList()}',
          );
        }
      } on RiderApiException catch (e) {
        if (e.statusCode == 404) {
          _activeTripPollTimer?.cancel();
          _activeTripPollTimer = null;
          return;
        }
      } catch (_) {}

      if (!mounted || !_ride.waitingForDriver || tries >= maxTries) return;
      final delay = tries <= 30
          ? const Duration(seconds: 2)
          : const Duration(seconds: 6);
      _activeTripPollTimer?.cancel();
      _activeTripPollTimer = Timer(delay, () => unawaited(tick()));
    }

    _activeTripPollTimer = Timer(Duration.zero, () => unawaited(tick()));
  }

  Future<void> _openActiveTrip(String tripId) async {
    if (_navigatingToActiveTrip || !mounted) return;
    _navigatingToActiveTrip = true;
    try {
      // If we were showing the in-sheet pending state, clear it as soon as we
      // transition into the active-trip screen.
      if (_ride.waitingForDriver) {
        _ride.destination = null;
        _resetRideQuote();
        _notifyRideUi();
      }
      final scope = _AppSettingsScope.of(context);
      final api = scope.riderApi;
      Widget screen = ActiveTripScreen(
        riderApi: api,
        tripId: tripId,
        inAppNotificationStore: scope.inAppNotificationStore,
      );
      try {
        final snap = await api.getTrip(tripId);
        final status = snap.status.trim().toUpperCase();
        if (status == 'FINISHED') {
          screen = TripFinishedPriceScreen(
            riderApi: api,
            tripId: tripId,
            inAppNotificationStore: scope.inAppNotificationStore,
            initialSnapshot: snap,
          );
        } else if (snap.isTerminal) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppLocalizations.of(context).t('statusCancelled'),
                ),
              ),
            );
          }
          return;
        }
      } catch (_) {
        // Fall back to live trip process screen.
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => screen),
      );
    } finally {
      _navigatingToActiveTrip = false;
    }
  }

  /// Resumes an in-flight trip when the rider re-opens the app
  /// (mirrors the rider bot picking up wherever the user left off).
  Future<void> _tryResumeActiveTrip() async {
    if (!mounted || !ApiConfig.isConfigured) return;
    final api = _AppSettingsScope.of(context).riderApi;
    try {
      final raw = await api.getActiveTrip();
      if (!mounted) return;
      final tripId = RiderApiService.parseActiveTripId(raw);
      if (tripId == null) return;
      await _openActiveTrip(tripId);
    } catch (_) {
      // Best-effort resume; user can still place a new request manually.
    }
  }

  Future<void> _cancelPendingRequestSilently(String id) async {
    if (!mounted || _ride.nativeRideOrderingUnavailable) return;
    final api = _AppSettingsScope.of(context).riderApi;
    try {
      final tripId = _ride.pendingTripId;
      if (tripId != null && tripId.isNotEmpty) {
        await api.cancelTrip(tripId);
      }
    } catch (_) {}
  }

  Future<void> _cancelPendingRequestFromSheet() async {
    final id = _ride.pendingRequestId;
    if (id == null || _ride.nativeRideOrderingUnavailable) return;
    final tripId = _ride.pendingTripId;
    final api = _AppSettingsScope.of(context).riderApi;
    // Stop background polling immediately so it doesn't spam /trips/active
    // while the user is cancelling.
    await _stopTripLive();
    _ride.rideBusy = true;
    _notifyRideUi();
    var cancelled = false;
    try {
      if (tripId != null && tripId.isNotEmpty) {
        await api.cancelTrip(tripId);
      } else {
        // No trip yet (driver not accepted) — try the optional request-cancel
        // route. If the backend implements it, this works immediately;
        // otherwise it 404s and we surface a clear message below.
        await api.cancelRequest(id);
      }
      cancelled = true;
    } on RiderApiException catch (e) {
      if (!mounted) return;
      _ride.rideBusy = false;
      _notifyRideUi();
      final msg = e.statusCode == 404
          ? 'Bekor qilish hozircha mavjud emas: haydovchi tayinlanmagan, '
                'va backendda `request-cancel` endpointi yo‘q. '
                'Server yangilangach bu tugma avtomatik ishlaydi.'
          : e.message;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
      // Resume background polling so we still navigate to ActiveTripScreen
      // when a driver eventually accepts.
      unawaited(_startWatchingForTripAfterConfirm());
    } finally {
      if (mounted && cancelled) {
        _ride.destination = null;
        _resetRideQuote();
        _notifyRideUi();
      }
    }
  }

  bool _isRideApiRouteMissing(RiderApiException e) =>
      e.statusCode == 404 || e.code == 'http_404';

  Future<void> _openRiderTelegramOrder() async {
    try {
      await launchUrl(
        Uri.parse(ApiConfig.riderTelegramBotUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  Future<void> _showRideOrderingUnavailableDialog({
    bool offerRetry = true,
  }) async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('orderNativeApiMissingTitle')),
        content: SingleChildScrollView(
          child: Text(l10n.t('orderNativeApiMissingBody')),
        ),
        actions: [
          if (offerRetry)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _ride.nativeRideOrderingUnavailable = false;
                _notifyRideUi();
              },
              child: Text(l10n.t('orderNativeOrderingRetry')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.t('back')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              unawaited(_openRiderTelegramOrder());
            },
            child: Text(l10n.t('loginOpenBot')),
          ),
        ],
      ),
    );
  }

  Future<void> _clearDestinationAndMaybeCancel() async {
    await _stopTripLive();
    final id = _ride.pendingRequestId;
    if (!mounted) return;
    _ride.destination = null;
    _resetRideQuote();
    _notifyRideUi();
    if (id != null) await _cancelPendingRequestSilently(id);
  }

  Future<void> _onDestinationSelected(PickedPlace result) async {
    await _stopTripLive();
    final prevId = _ride.pendingRequestId;
    if (!mounted) return;
    if (_isValidLatLng(result.latLng)) {
      _animateMapTo(result.latLng, MapPremiumDefaults.initialZoom);
    }
    final pickup = _isValidLatLng(_center) ? _center : _lastValidCenter;
    final hasCoords = _isValidLatLng(pickup) && _isValidLatLng(result.latLng);
    final hMeters = hasCoords ? _haversineMeters(pickup, result.latLng) : null;
    if (prevId == null) {
      _resetRideQuote();
      _ride.destination = result;
      _ride.distanceMeters = hMeters;
      _ride.routingBusy = hasCoords;
      _notifyRideUi();
    } else {
      _destinationQuoteDebounce?.cancel();
      _destinationQuoteToken++;
      _ride.destination = result;
      _ride.estimateReady = false;
      _ride.serverEstimatedPriceSom = null;
      _ride.quoteBusy = false;
      _ride.distanceMeters = hMeters;
      _ride.routingBusy = hasCoords;
      _notifyRideUi();
      _scheduleDebouncedDestinationQuote();
    }
    if (hasCoords) {
      unawaited(_refineRouteWithOsrm(pickup, result.latLng));
    }
    if (prevId == null) {
      // Auto-create request + server quote so approximate price appears.
      unawaited(_autoPrepareRequestAndQuoteForDestination());
    }
  }

  /// Localized snackbar for rider order APIs (create / confirm / shared errors).
  String _riderOrderApiUserMessage(RiderApiException e, AppLocalizations l10n) {
    final c = e.code.toLowerCase().replaceAll('-', '_');
    final sc = e.statusCode;
    if (sc == 403 &&
        (c == 'legal_required' ||
            c.contains('legal_required') ||
            c == 'legalrequired')) {
      return l10n.t('destinationLegalRequired');
    }
    if (sc == 403 &&
        (c.contains('phone_required') ||
            c == 'phonerequired' ||
            c.contains('phone_missing'))) {
      return l10n.t('orderErrPhoneRequired');
    }
    if (sc == 409 &&
        (c.contains('duplicate') ||
            c.contains('conflict') ||
            c == 'duplicate_pending')) {
      return l10n.t('destinationConflictPending');
    }
    if (sc == 409 || sc == 410 || sc == 412) {
      if (c.contains('expired') ||
          c.contains('conflict') ||
          c.contains('gone') ||
          c.contains('stale')) {
        return l10n.t('orderErrExpiredOrConflict');
      }
    }
    if (sc == 410 || c.contains('expired') || c.contains('conflict')) {
      return l10n.t('orderErrExpiredOrConflict');
    }
    return e.message;
  }

  /// Localized snackbar text for POST .../destination failures.
  String _destinationErrorUserMessage(
    RiderApiException e,
    AppLocalizations l10n,
  ) {
    final c = e.code.toLowerCase();
    final sc = e.statusCode;
    if (sc == 403 &&
        (c == 'legal_required' ||
            c.contains('legal_required') ||
            c == 'legalrequired')) {
      return l10n.t('destinationLegalRequired');
    }
    if (sc == 404 && (c == 'not_found' || c.contains('not_found'))) {
      return l10n.t('destinationNotFound');
    }
    if (sc == 409 &&
        (c.contains('duplicate') ||
            c.contains('conflict') ||
            c == 'duplicate_pending')) {
      return l10n.t('destinationConflictPending');
    }
    return _riderOrderApiUserMessage(e, l10n);
  }

  Future<void> _autoPrepareRequestAndQuoteForDestination() async {
    if (!mounted) return;
    if (!ApiConfig.isConfigured || _ride.nativeRideOrderingUnavailable) return;
    if (_ride.destination == null) return;
    // Server already told us this rider is blocked; don't hit the endpoint
    // until the user explicitly retries via the blocked panel.
    if (_ride.blockedFromRequests) return;

    final captured = _destinationQuoteToken;
    _ride.quoteBusy = true;
    _notifyRideUi();

    try {
      if (_ride.pendingRequestId == null) {
        final p = _isValidLatLng(_center) ? _center : _lastValidCenter;
        final api = _AppSettingsScope.of(context).riderApi;
        _rideClientRequestId ??= _newClientRequestId();
        final created = await api.createRequest(
          lat: p.latitude,
          lng: p.longitude,
          clientRequestId: _rideClientRequestId,
        );
        if (!mounted || captured != _destinationQuoteToken) return;
        _ride.pendingRequestId = created.id;
        // Successful create: anti-abuse block (if any) is no longer active.
        _clearAbuseBlock();
        _notifyRideUi();
      }

      await _refreshServerQuoteForCurrentDestination(showErrors: true);
    } on RiderApiException catch (e) {
      if (!mounted || captured != _destinationQuoteToken) return;
      if (_isRideApiRouteMissing(e)) {
        _ride.nativeRideOrderingUnavailable = true;
        _ride.quoteBusy = false;
        _notifyRideUi();
        await _showRideOrderingUnavailableDialog();
        return;
      }
      if (e.isAbuseBlocked) {
        _applyAbuseBlock(e);
        return;
      }
      _ride.quoteBusy = false;
      _notifyRideUi();
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_destinationErrorUserMessage(e, l10n))),
      );
    } catch (_) {
      if (!mounted || captured != _destinationQuoteToken) return;
      _ride.quoteBusy = false;
      _notifyRideUi();
    }
  }

  /// OSRM road distance for display only — fare always comes from the server.
  Future<void> _refineRouteWithOsrm(LatLng from, LatLng to) async {
    final token = ++_routeRevToken;
    try {
      final route = await _routingService.route(from, to);
      if (!mounted || token != _routeRevToken) return;
      if (route == null) {
        _ride.routingBusy = false;
        _notifyRideUi();
        return;
      }
      _ride.distanceMeters = route.distanceMeters;
      _ride.routingBusy = false;
      _notifyRideUi();
    } catch (_) {
      if (!mounted || token != _routeRevToken) return;
      _ride.routingBusy = false;
      _notifyRideUi();
    }
  }

  void _scheduleDebouncedDestinationQuote() {
    if (_ride.nativeRideOrderingUnavailable) return;
    _destinationQuoteDebounce?.cancel();
    _ride.quoteBusy = true;
    _notifyRideUi();
    _destinationQuoteDebounce = Timer(const Duration(milliseconds: 500), () {
      _destinationQuoteDebounce = null;
      unawaited(_refreshServerQuoteForCurrentDestination(showErrors: true));
    });
  }

  Future<void> _refreshServerQuoteForCurrentDestination({
    required bool showErrors,
  }) async {
    if (!mounted || _ride.nativeRideOrderingUnavailable) return;
    final id = _ride.pendingRequestId;
    final dest = _ride.destination;
    if (id == null || dest == null) return;
    final l10n = AppLocalizations.of(context);
    final captured = _destinationQuoteToken;
    _ride.quoteBusy = true;
    _notifyRideUi();
    try {
      final api = _AppSettingsScope.of(context).riderApi;
      final updated = await api.setDestination(
        requestId: id,
        lat: dest.latLng.latitude,
        lng: dest.latLng.longitude,
        name: dest.address,
      );
      if (!mounted || captured != _destinationQuoteToken) return;
      final price = updated.estimatedPriceSom;
      if (price == null) {
        _ride.estimateReady = false;
        _ride.serverEstimatedPriceSom = null;
        _ride.quoteBusy = false;
        _notifyRideUi();
        if (showErrors) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.t('estimatedPriceNotReturned'))),
          );
        }
        return;
      }
      _ride.estimateReady = true;
      _ride.serverEstimatedPriceSom = price;
      _ride.quoteBusy = false;
      _notifyRideUi();
      final scope = _AppSettingsScope.of(context);
      unawaited(
        scope.inAppNotificationStore.add(
          title: l10n.t('fare'),
          body: l10n
              .t('notificationFareEstimateBody')
              .replaceAll('{price}', price.toString()),
          kind: 'fare_estimate',
        ),
      );
    } on RiderApiException catch (e) {
      if (!mounted || captured != _destinationQuoteToken) return;
      _ride.estimateReady = false;
      _ride.serverEstimatedPriceSom = null;
      _ride.quoteBusy = false;
      _notifyRideUi();
      if (_isRideApiRouteMissing(e)) {
        _ride.nativeRideOrderingUnavailable = true;
        _notifyRideUi();
        await _showRideOrderingUnavailableDialog();
        return;
      }
      if (showErrors && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_destinationErrorUserMessage(e, l10n))),
        );
      }
    } catch (e) {
      if (!mounted || captured != _destinationQuoteToken) return;
      _ride.quoteBusy = false;
      _notifyRideUi();
      if (showErrors && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _onRidePrimaryPressed() async {
    final l10n = AppLocalizations.of(context);
    final dest = _ride.destination;
    if (dest == null) return;

    if (!ApiConfig.isConfigured) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.t('apiNotConfigured'))));
      return;
    }

    if (_ride.nativeRideOrderingUnavailable) {
      await _showRideOrderingUnavailableDialog();
      return;
    }

    final p = _isValidLatLng(_center) ? _center : _lastValidCenter;
    final api = _AppSettingsScope.of(context).riderApi;

    // 1) Create pickup request if needed, then always load destination quote
    // (POST .../destination) so [estimated_price] is never skipped.
    if (_ride.pendingRequestId == null) {
      if (_ride.blockedFromRequests) {
        // Server already told us the rider is blocked; don't fire another
        // create until they tap Retry on the blocked panel.
        return;
      }
      _ride.rideBusy = true;
      _notifyRideUi();
      try {
        _rideClientRequestId ??= _newClientRequestId();
        final created = await api.createRequest(
          lat: p.latitude,
          lng: p.longitude,
          clientRequestId: _rideClientRequestId,
        );
        if (!mounted) return;
        _ride.pendingRequestId = created.id;
        _clearAbuseBlock();
        _ride.rideBusy = false;
        _notifyRideUi();
      } on RiderApiException catch (e) {
        if (!mounted) return;
        _ride.rideBusy = false;
        _notifyRideUi();
        if (_isRideApiRouteMissing(e)) {
          _ride.nativeRideOrderingUnavailable = true;
          _notifyRideUi();
          await _showRideOrderingUnavailableDialog();
          return;
        }
        if (e.isAbuseBlocked) {
          _applyAbuseBlock(e);
          return;
        }
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          SnackBar(content: Text(_riderOrderApiUserMessage(e, l10n))),
        );
        return;
      } catch (e) {
        if (!mounted) return;
        _ride.rideBusy = false;
        _notifyRideUi();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
        return;
      }
    }

    // 2) Server estimate only — same gesture must not confirm (rider must see
    // the price and tap again to accept / dispatch).
    if (!_ride.estimateReady) {
      _destinationQuoteDebounce?.cancel();
      _ride.rideBusy = true;
      _notifyRideUi();
      try {
        await _refreshServerQuoteForCurrentDestination(showErrors: true);
      } finally {
        if (mounted) {
          _ride.rideBusy = false;
          _notifyRideUi();
        }
      }
      return;
    }

    // 3) Confirm — only after [estimateReady] (explicit second tap).
    final id = _ride.pendingRequestId;
    if (id == null) return;
    _ride.rideBusy = true;
    _notifyRideUi();
    try {
      final confirmed = await api.confirmRequest(id);
      if (!mounted) return;
      // Confirm finished; allow user to cancel while waiting for a driver.
      _ride.rideBusy = false;
      _ride.waitingForDriver = true;
      _ride.pendingTripId = confirmed.tripId;
      _notifyRideUi();
      final tripId = confirmed.tripId;
      if (tripId != null && tripId.isNotEmpty) {
        unawaited(_openActiveTrip(tripId));
      } else {
        unawaited(_startWatchingForTripAfterConfirm());
      }
    } on RiderApiException catch (e) {
      if (!mounted) return;
      _ride.rideBusy = false;
      _ride.waitingForDriver = false;
      _notifyRideUi();
      if (_isRideApiRouteMissing(e)) {
        _ride.nativeRideOrderingUnavailable = true;
        _notifyRideUi();
        await _showRideOrderingUnavailableDialog();
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(content: Text(_riderOrderApiUserMessage(e, l10n))),
      );
    } catch (e) {
      if (!mounted) return;
      _ride.rideBusy = false;
      _ride.waitingForDriver = false;
      _notifyRideUi();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  void dispose() {
    _activeTripPollTimer?.cancel();
    _activeTripPollTimer = null;
    _destinationQuoteDebounce?.cancel();
    _destinationQuoteDebounce = null;
    _rideUiEpoch.dispose();
    _pickupGeocodeDebounce?.cancel();
    _recenterAnim?.dispose();
    _pickupUi.dispose();
    _pinAnim.dispose();
    super.dispose();
  }

  void _schedulePickupReverseGeocode() {
    _pickupGeocodeDebounce?.cancel();
    _pickupGeocodeDebounce = Timer(const Duration(milliseconds: 650), () {
      _reverseGeocodePickup(_center);
    });
  }

  /// Moves the camera after [FlutterMap] has layout (avoids blank tiles on cold start).
  void _scheduleMapMove(LatLng dest, double zoom) {
    if (!_isValidLatLng(dest)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(dest, zoom);
      } catch (_) {}
    });
  }

  void _animateMapTo(LatLng dest, double zoom) {
    if (!_isValidLatLng(dest)) return;

    // Flutter Web: driving [MapController.move] from an [AnimationController]
    // every frame hits engine assertions in window.dart and can spam the console.
    // Use one [move] after layout instead (no tween on web).
    if (kIsWeb) {
      _recenterAnim?.dispose();
      _recenterAnim = null;
      _recenterTick = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(dest, zoom);
      });
      return;
    }

    // Mobile/desktop: smooth tween after layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final start = _mapController.camera.center;
      final startZoom = _mapController.camera.zoom;

      _recenterAnim?.dispose();
      _recenterAnim = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 420),
      );
      final controller = _recenterAnim!;
      final curve = CurvedAnimation(
        parent: controller,
        curve: Curves.easeOutCubic,
      );
      final latTween = Tween<double>(begin: start.latitude, end: dest.latitude);
      final lngTween = Tween<double>(begin: start.longitude, end: dest.longitude);
      final zoomTween = Tween<double>(begin: startZoom, end: zoom);

      _recenterTick = () {
        final t = curve.value;
        _mapController.move(
          LatLng(latTween.transform(t), lngTween.transform(t)),
          zoomTween.transform(t),
        );
      };

      controller
        ..addListener(_recenterTick!)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed || s == AnimationStatus.dismissed) {
            if (_recenterTick != null) controller.removeListener(_recenterTick!);
            _recenterTick = null;
          }
        })
        ..forward();
    });
  }

  Future<void> _returnToMyLocation() async {
    // Priority:
    // 1) app's shared/default pickup center
    // 2) fallback to GPS only if default isn't available
    LatLng target;
    if (_isValidLatLng(_defaultPickupCenter)) {
      target = _defaultPickupCenter;
    } else if (_lastGpsCenter != null && _isValidLatLng(_lastGpsCenter!)) {
      target = _lastGpsCenter!;
    } else {
      final pos = await _locationService.getCurrentPosition(
        mode: LocationAccuracyMode.balanced,
        timeout: const Duration(seconds: 5),
      );
      target = pos == null
          ? _lastValidCenter
          : LatLng(pos.latitude, pos.longitude);
    }

    final safeTarget = _isValidLatLng(target) ? target : _lastValidCenter;

    _center = safeTarget;
    _lastValidCenter = safeTarget;
    _pickupUi.value = _pickupUi.value.copyWith(pickupIsCustom: false);
    _animateMapTo(safeTarget, MapPremiumDefaults.initialZoom);
    _schedulePickupReverseGeocode();
  }

  Future<void> _reverseGeocodePickup(LatLng p) async {
    if (!_isValidLatLng(p)) return;
    final token = ++_pickupRevToken;
    // Don’t clear the last good address while loading; it causes flicker
    // and makes the UI look “broken” when the geocoder rate-limits.
    _pickupUi.value = _pickupUi.value.copyWith(loadingPickupAddress: true);

    try {
      final place = await _reverseGeocodingService.reverseGeocode(
        p,
        acceptLanguage: _acceptLanguage,
        requestTimeout: const Duration(seconds: 10),
      );
      if (!mounted || token != _pickupRevToken) return;
      // We keep 2-line UI. Split on first comma if possible.
      final trimmed = place.trim();
      final idx = trimmed.indexOf(',');
      final line1 = idx == -1 ? trimmed : trimmed.substring(0, idx).trim();
      final line2 = idx == -1 ? '' : trimmed.substring(idx + 1).trim();
      _pickupUi.value = _pickupUi.value.copyWith(
        loadingPickupAddress: false,
        pickupLine1: line1.isEmpty ? '—' : line1,
        pickupLine2: line2,
      );
    } catch (_) {
      if (!mounted || token != _pickupRevToken) return;
      _pickupUi.value = _pickupUi.value.copyWith(loadingPickupAddress: false);
    }
  }

  Future<void> _bootstrapMapCenter() async {
    var target = _center;

    final saved = await MapCenterPrefs.read();
    if (saved != null && _isValidLatLng(saved)) {
      target = saved;
    }

    final last = await _locationService.getLastKnownPositionIfPermitted();
    if (last != null) {
      target = LatLng(last.latitude, last.longitude);
    }

    _pickupUi.value = _pickupUi.value.copyWith(locating: true);
    try {
      final pos = await _locationService.getCurrentPosition(
        mode: LocationAccuracyMode.balanced,
        timeout: const Duration(seconds: 5),
      );
      if (pos != null) {
        target = LatLng(pos.latitude, pos.longitude);
      }
    } catch (_) {
      // Keep saved / last-known target.
    } finally {
      if (mounted) {
        _pickupUi.value = _pickupUi.value.copyWith(locating: false);
      }
    }

    if (!mounted || !_isValidLatLng(target)) return;

    _center = target;
    _lastValidCenter = target;
    _defaultPickupCenter = target;
    _lastGpsCenter = target;
    unawaited(MapCenterPrefs.write(target));
    _pickupUi.value = _pickupUi.value.copyWith(pickupIsCustom: false);
    _scheduleMapMove(target, MapPremiumDefaults.initialZoom);
    _schedulePickupReverseGeocode();
  }

  void _applyMapCenter(LatLng next, {bool reverseGeocode = true}) {
    if (!_isValidLatLng(next)) return;
    _center = next;
    _lastValidCenter = next;
    _defaultPickupCenter = next;
    _lastGpsCenter = next;
    unawaited(MapCenterPrefs.write(next));
    _pickupUi.value = _pickupUi.value.copyWith(pickupIsCustom: false);
    if (!mounted) return;
    _scheduleMapMove(next, MapPremiumDefaults.initialZoom);
    if (reverseGeocode) {
      _reverseGeocodePickup(next);
    } else {
      _schedulePickupReverseGeocode();
    }
  }

  Widget _pickupMapCenterPin() {
    return ValueListenableBuilder<_PickupUiState>(
      valueListenable: _pickupUi,
      builder: (context, ui, _) {
        if (ui.pickupIsCustom) {
          const bodyPx = 52.0;
          final bodyScale = bodyPx / MapMarkerSizes.pickupDefaultSide;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RiderPickupPinMarker(scale: bodyScale, custom: true),
              Container(
                width: 4,
                height: 18,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 11),
            ],
          );
        }
        return const PulsingUserLocationMarker();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      body: Stack(
        children: [
          if (kIsWeb)
            FlutterMap(
              mapController: _mapController,
              options: _mapOptions,
              children: [
                AppOsmTileLayer(),
              ],
            )
          else
            RepaintBoundary(
              child: FlutterMap(
                mapController: _mapController,
                options: _mapOptions,
                children: [
                  AppOsmTileLayer(),
                ],
              ),
            ),
          const MinimalMapAttribution(),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Align(
                alignment: Alignment.topCenter,
                child: ValueListenableBuilder<_PickupUiState>(
                  valueListenable: _pickupUi,
                  builder: (context, ui, _) {
                    return PremiumPickupAddressCard(
                      title: l10n.t('pickupLocation'),
                      line1: ui.loadingPickupAddress
                          ? '…'
                          : (ui.pickupLine1 == '—'
                                ? l10n.t('addressNotFound')
                                : ui.pickupLine1),
                      line2: ui.pickupLine2,
                    );
                  },
                ),
              ),
            ),
          ),

          // Settings button (top-right)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topRight,
                child: PremiumMapIconButton(
                  icon: Icons.person_outline,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // My location button (bottom-right) — clear the "Qayerga?" bar (112) or
          // sit just above the order sheet (tight bottom inset).
          ValueListenableBuilder<int>(
            valueListenable: _rideUiEpoch,
            builder: (context, _, _) {
              final orderOpen = _ride.destination != null;
              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    orderOpen ? 56 : 112,
                  ),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: PremiumMyLocationFab(
                      onPressed: _returnToMyLocation,
                    ),
                  ),
                ),
              );
            },
          ),

          // Bottom ride UI — [ValueListenableBuilder] so map/tiles are not rebuilt
          // on every price or loading tick.
          ValueListenableBuilder<int>(
            valueListenable: _rideUiEpoch,
            builder: (context, _, _) {
              final sheet = _ride;
              final dest = sheet.destination;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (dest != null)
                    SafeArea(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: ValueListenableBuilder<_PickupUiState>(
                            valueListenable: _pickupUi,
                            builder: (context, ui, _) {
                              final pickupText = ui.pickupLine1 == '—'
                                  ? l10n.t('addressNotFound')
                                  : (ui.pickupLine2.isEmpty
                                        ? ui.pickupLine1
                                        : '${ui.pickupLine1}, ${ui.pickupLine2}');

                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: [
                                    BoxShadow(
                                      color: theme.shadowColor.withValues(
                                        alpha: 0.14,
                                      ),
                                      blurRadius: 28,
                                      offset: const Offset(0, 12),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        const Spacer(),
                                        IconButton(
                                          onPressed:
                                              (sheet.rideBusy ||
                                                  sheet.quoteBusy)
                                              ? null
                                              : _clearDestinationAndMaybeCancel,
                                          icon: const Icon(Icons.close),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.my_location,
                                          size: 18,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            pickupText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.flag,
                                          size: 18,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            dest.address,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    if (sheet.blockedFromRequests)
                                      _BlockedFromRequestsPanel(
                                        message: sheet.blockedMessage,
                                        retryAfterSeconds:
                                            sheet.blockedRetryAfterSeconds,
                                        blockedAt: sheet.blockedAt,
                                        busy: sheet.rideBusy ||
                                            sheet.quoteBusy,
                                        onRetry: _retryAfterBlock,
                                        l10n: l10n,
                                        theme: theme,
                                      )
                                    else
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: sheet.waitingForDriver
                                          ? RefreshIndicator(
                                              onRefresh:
                                                  _refreshActiveTripWhileWaitingForSheet,
                                              child: SingleChildScrollView(
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                    minHeight: 56,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                        child: Text(
                                                          l10n.t(
                                                            'orderConfirmed',
                                                          ),
                                                          style: theme
                                                              .textTheme
                                                              .bodyMedium
                                                              ?.copyWith(
                                                                color: theme
                                                                    .colorScheme
                                                                    .onSurface,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            )
                                          : Row(
                                              children: [
                                                Container(
                                                  width: 42,
                                                  height: 42,
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFFFD400,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          14,
                                                        ),
                                                  ),
                                                  child: const Icon(
                                                    Icons.local_taxi,
                                                    color: Colors.black,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        l10n.t('defaultTaxi'),
                                                        style: theme
                                                            .textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                              color: theme
                                                                  .colorScheme
                                                                  .onSurface,
                                                            ),
                                                      ),
                                                      Builder(
                                                        builder: (_) {
                                                          final loading =
                                                              sheet.quoteBusy ||
                                                              (sheet.pendingRequestId !=
                                                                      null &&
                                                                  !sheet
                                                                      .estimateReady &&
                                                                  !sheet
                                                                      .nativeRideOrderingUnavailable);
                                                          final quote = sheet
                                                              .serverEstimatedPriceSom;
                                                          final label = loading
                                                              ? l10n.t(
                                                                  'priceFromServerLoading',
                                                                )
                                                              : quote != null
                                                              ? '${_formatSomInt(quote)} so‘m'
                                                              : l10n.t(
                                                                  'priceOnRequest',
                                                                );
                                                          return Text(
                                                            label,
                                                            style: theme
                                                                .textTheme
                                                                .bodyMedium
                                                                ?.copyWith(
                                                                  color: theme
                                                                      .hintColor,
                                                                ),
                                                          );
                                                        },
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (sheet.routingBusy &&
                                                    sheet.distanceMeters ==
                                                        null)
                                                  const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                else
                                                  Text(
                                                    _formatDistanceMeters(
                                                      sheet.distanceMeters,
                                                    ),
                                                    style: theme
                                                        .textTheme
                                                        .titleSmall
                                                        ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                    ),
                                    if (!sheet.blockedFromRequests) ...[
                                      const SizedBox(height: 14),
                                      SizedBox(
                                        height: 50,
                                        child: FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                sheet.waitingForDriver
                                                ? theme
                                                      .colorScheme
                                                      .surfaceContainerHighest
                                                : const Color(0xFFFFD400),
                                            foregroundColor:
                                                sheet.waitingForDriver
                                                ? theme.colorScheme.onSurface
                                                : Colors.black,
                                          ),
                                          // First tap: create + quote only. Second tap (after price):
                                          // confirm / dispatch. Disabled while a network step runs.
                                          onPressed: sheet.rideBusy || sheet.quoteBusy
                                              ? null
                                              : (sheet.waitingForDriver
                                                    ? _cancelPendingRequestFromSheet
                                                    : _onRidePrimaryPressed),
                                          child: Text(
                                            sheet.waitingForDriver
                                                ? l10n.t('cancelOrder')
                                                : (!sheet.estimateReady
                                                      ? l10n.t(
                                                          'orderSubmitDestination',
                                                        )
                                                      : l10n.t('confirmOrder')),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  // Destination search bar only before a drop-off is chosen; the
                  // order sheet above already shows pickup → destination.
                  if (dest == null)
                    SafeArea(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          child: PremiumWhereToBar(
                            label: l10n.t('whereTo'),
                            trailing: PremiumYellowIconButton(
                              icon: Icons.chevron_right,
                              onTap: () async {
                                final ui = _pickupUi.value;
                                final p = _isValidLatLng(_center)
                                    ? _center
                                    : _lastValidCenter;
                                final pickupAddress = ui.pickupLine1 == '—'
                                    ? l10n.t('addressNotFound')
                                    : (ui.pickupLine2.isEmpty
                                          ? ui.pickupLine1
                                          : '${ui.pickupLine1}, ${ui.pickupLine2}');
                                final result = await Navigator.of(context)
                                    .push<PickedPlace>(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            buildDestinationSearchScreen(
                                          pickupAddress: pickupAddress,
                                          pickupLatLng: p,
                                        ),
                                      ),
                                    );
                                if (result == null) return;
                                if (!mounted) return;
                                await _onDestinationSelected(result);
                              },
                            ),
                            onTap: () async {
                              final ui = _pickupUi.value;
                              final p = _isValidLatLng(_center)
                                  ? _center
                                  : _lastValidCenter;
                              final pickupAddress = ui.pickupLine1 == '—'
                                  ? l10n.t('addressNotFound')
                                  : (ui.pickupLine2.isEmpty
                                        ? ui.pickupLine1
                                        : '${ui.pickupLine1}, ${ui.pickupLine2}');
                              final result = await Navigator.of(context)
                                  .push<PickedPlace>(
                                    MaterialPageRoute(
                                      builder: (_) => buildDestinationSearchScreen(
                                        pickupAddress: pickupAddress,
                                        pickupLatLng: p,
                                      ),
                                    ),
                                  );
                              if (result == null) return;
                              if (!mounted) return;
                              await _onDestinationSelected(result);
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          // Last in stack: paints above map + bottom "Qayerga?" / order sheet.
          IgnorePointer(
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                elevation: 0,
                shadowColor: Colors.transparent,
                child: AnimatedBuilder(
                  animation: _pinLift,
                  builder: (context, child) {
                    final t = _pinLift.value;
                    return Transform.translate(
                      offset: Offset(0, -12 * t),
                      child: Transform.scale(
                        scale: 1.0 + 0.04 * t,
                        child: child,
                      ),
                    );
                  },
                  child: _pickupMapCenterPin(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmLogoutAndReturnHome(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.t('attention')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.t('logoutConfirmBody')),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.t('signOut')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.t('dismissCancel')),
            ),
          ],
        ),
      );
    },
  );
  if (go != true || !context.mounted) return;
  final scope = _AppSettingsScope.of(context);
  await scope.riderApi.logout();
  await scope.onRiderLoggedOut();
  if (context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _surnameCtrl = TextEditingController();
  bool _seeded = false;
  String? _birthdayYmd;
  String _birthdayDisplay = '';
  late String _initialName;
  late String _initialSurname;
  String? _initialBd;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _surnameCtrl.dispose();
    super.dispose();
  }

  static String _formatDmy(String? ymd) {
    if (ymd == null || ymd.length < 10) return '';
    final parts = ymd.split('-');
    if (parts.length != 3) return '';
    return '${parts[2].padLeft(2, '0')}.${parts[1].padLeft(2, '0')}.${parts[0]}';
  }

  static DateTime? _tryParseYmd(String? ymd) {
    if (ymd == null || ymd.length < 10) return null;
    return DateTime.tryParse(ymd.substring(0, 10));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    final s = _AppSettingsScope.of(context);
    _initialName = s.riderGivenName;
    _initialSurname = s.riderSurname;
    _initialBd = s.riderBirthdayYmd;
    _nameCtrl.text = _initialName;
    _surnameCtrl.text = _initialSurname;
    _birthdayYmd = _initialBd;
    _birthdayDisplay = _formatDmy(_birthdayYmd);
    _nameCtrl.addListener(_onFieldChanged);
    _surnameCtrl.addListener(_onFieldChanged);
  }

  void _onFieldChanged() => setState(() {});

  bool get _dirty {
    return _nameCtrl.text.trim() != _initialName.trim() ||
        _surnameCtrl.text.trim() != _initialSurname.trim() ||
        (_birthdayYmd ?? '') != (_initialBd ?? '');
  }

  bool get _canSave => _nameCtrl.text.trim().isNotEmpty && _dirty && !_saving;

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final initial = _tryParseYmd(_birthdayYmd) ?? DateTime(now.year - 20);
    var first = initial;
    if (first.isAfter(now)) first = now;
    if (first.isBefore(DateTime(1900))) first = DateTime(1900);
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottom = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: _BirthdayCupertinoSheet(
            initialDate: first,
            minDate: DateTime(1900),
            maxDate: now,
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    final ymd =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      _birthdayYmd = ymd;
      _birthdayDisplay = _formatDmy(ymd);
    });
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final scope = _AppSettingsScope.of(context);
    setState(() => _saving = true);
    try {
      await scope.updateRiderProfile(
        name: _nameCtrl.text.trim(),
        surname: _surnameCtrl.text.trim(),
        birthdayYmd: _birthdayYmd,
      );
      if (!mounted) return;
      _initialName = _nameCtrl.text.trim();
      _initialSurname = _surnameCtrl.text.trim();
      _initialBd = _birthdayYmd;
      setState(() => _saving = false);
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scope = _AppSettingsScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('editProfile')),
        actions: [
          IconButton(
            tooltip: l10n.t('signOut'),
            onPressed: () => _confirmLogoutAndReturnHome(context),
            icon: const Icon(
              Icons.meeting_room_outlined,
              color: Color(0xFFE53935),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: CircleAvatar(
                radius: 48,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: Icon(Icons.person, size: 52, color: theme.hintColor),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              scope.riderDisplayName,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              scope.riderPhoneE164,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.hintColor,
              ),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: l10n.t('firstName'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _surnameCtrl,
              decoration: InputDecoration(
                labelText: l10n.t('surname'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _pickBirthday,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.t('dateOfBirth'),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    suffixIcon: const Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(
                    _birthdayDisplay.isEmpty ? '—' : _birthdayDisplay,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.brightness == Brightness.dark
                      ? theme.colorScheme.primary
                      : const Color(0xFF424242),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      theme.colorScheme.surfaceContainerHighest,
                  disabledForegroundColor: theme.hintColor,
                ),
                child: _saving
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.t('saveProfile')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _intlLocaleTagFor(Locale locale) {
  if (locale.languageCode == 'ru') return 'ru';
  if (locale.languageCode == 'uz') {
    if (locale.countryCode == 'Cyrl') return 'uz_Cyrl';
    return 'uz';
  }
  return 'en';
}

class _BirthdayCupertinoSheet extends StatefulWidget {
  const _BirthdayCupertinoSheet({
    required this.initialDate,
    required this.minDate,
    required this.maxDate,
  });

  final DateTime initialDate;
  final DateTime minDate;
  final DateTime maxDate;

  @override
  State<_BirthdayCupertinoSheet> createState() =>
      _BirthdayCupertinoSheetState();
}

class _BirthdayCupertinoSheetState extends State<_BirthdayCupertinoSheet> {
  late DateTime _selected;
  late final ValueNotifier<DateTime> _heading;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialDate;
    _heading = ValueNotifier(widget.initialDate);
  }

  @override
  void dispose() {
    _heading.dispose();
    super.dispose();
  }

  String _formatHeading(DateTime d, String intlTag) {
    try {
      return DateFormat('EEEE, d MMMM y', intlTag).format(d);
    } catch (_) {
      return DateFormat('EEEE, d MMMM y').format(d);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final intlTag = _intlLocaleTagFor(locale);

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.t('selectDateTitle'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<DateTime>(
                valueListenable: _heading,
                builder: (context, d, _) {
                  return Text(
                    _formatHeading(d, intlTag),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.55,
                      ),
                    ),
                    textAlign: TextAlign.center,
                  );
                },
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 216,
                child: CupertinoTheme(
                  data: CupertinoThemeData(
                    brightness: theme.brightness,
                    textTheme: CupertinoTextThemeData(
                      dateTimePickerTextStyle: TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontSize: 21,
                      ),
                    ),
                  ),
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: widget.initialDate,
                    minimumDate: widget.minDate,
                    maximumDate: widget.maxDate,
                    dateOrder: DatePickerDateOrder.dmy,
                    onDateTimeChanged: (d) {
                      _selected = d;
                      _heading.value = d;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brightness == Brightness.dark
                        ? theme.colorScheme.onSurface
                        : Colors.black,
                    foregroundColor: theme.brightness == Brightness.dark
                        ? theme.colorScheme.surface
                        : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context, _selected),
                  child: Text(l10n.t('datePickerConfirm')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String _adminTelegramUsername = 'nonfindable';

  Future<void> _contactAdminOnTelegram() async {
    final deepLink = Uri.parse('tg://resolve?domain=$_adminTelegramUsername');
    final webLink = Uri.parse('https://t.me/$_adminTelegramUsername');

    try {
      final ok = await launchUrl(
        deepLink,
        mode: LaunchMode.externalApplication,
      );
      if (ok) return;
    } catch (_) {
      // Fall back to web link.
    }
    await launchUrl(webLink, mode: LaunchMode.externalApplication);
  }

  Future<void> _inviteFriendsOnTelegram(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    final pkg = info.packageName;

    // Prefer a stable app link for forwarding.
    final appUrl = Uri.parse(
      'https://play.google.com/store/apps/details?id=$pkg',
    );
    final text = 'YettiQanot Rider ilovasini yuklab oling';

    final deepLink = Uri.parse(
      'tg://msg_url?url=${Uri.encodeComponent(appUrl.toString())}&text=${Uri.encodeComponent(text)}',
    );
    final webLink = Uri.parse(
      'https://t.me/share/url?url=${Uri.encodeComponent(appUrl.toString())}&text=${Uri.encodeComponent(text)}',
    );

    try {
      final ok = await launchUrl(
        deepLink,
        mode: LaunchMode.externalApplication,
      );
      if (ok) return;
    } catch (_) {
      // Fall back to web share.
    }
    await launchUrl(webLink, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scope = _AppSettingsScope.of(context);
    final riderName = scope.riderDisplayName;
    final riderPhoneE164 = scope.riderPhoneE164;

    Widget section(List<Widget> children) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(children: children),
      );
    }

    Widget item({
      required IconData icon,
      required String title,
      String? subtitle,
      VoidCallback? onTap,
    }) {
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('settings'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EditProfileScreen(),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          child: Icon(Icons.person, color: theme.hintColor),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                riderName,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                riderPhoneE164,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.hintColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: theme.hintColor),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            section([
              item(
                icon: Icons.logout,
                title: l10n.t('signOut'),
                onTap: () => _confirmLogoutAndReturnHome(context),
              ),
              item(
                icon: Icons.receipt_long,
                title: l10n.t('tripHistory'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const TripHistoryScreen(),
                    ),
                  );
                },
              ),
              item(
                icon: Icons.map_outlined,
                title: l10n.t('myPlaces'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MyPlacesScreen()),
                  );
                },
              ),
            ]),
            const SizedBox(height: 14),
            section([
              item(
                icon: Icons.group_add_outlined,
                title: l10n.t('inviteFriends'),
                onTap: () => _inviteFriendsOnTelegram(context),
              ),
              item(
                icon: Icons.directions_car_filled_outlined,
                title: l10n.t('becomeDriver'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const BecomeDriverScreen(),
                    ),
                  );
                },
              ),
              item(
                icon: Icons.call_outlined,
                title: l10n.t('contactUs'),
                onTap: _contactAdminOnTelegram,
              ),
              item(
                icon: Icons.notifications_none,
                title: l10n.t('news'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RiderNotificationsScreen(
                        store: scope.inAppNotificationStore,
                      ),
                    ),
                  );
                },
              ),
              item(
                icon: Icons.article_outlined,
                title: l10n.t('yangiliklar'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RiderNewsFeedScreen(
                        riderApi: scope.riderApi,
                      ),
                    ),
                  );
                },
              ),
            ]),
            const SizedBox(height: 14),
            section([
              item(
                icon: Icons.settings_outlined,
                title: l10n.t('settings'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AppSettingsScreen(),
                    ),
                  );
                },
              ),
              item(
                icon: Icons.info_outline,
                title: l10n.t('about'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AboutAppScreen()),
                  );
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});

  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen> {
  String? _version;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = info.version);
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('aboutApp'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const SizedBox(height: 16),
              const TransparentAppLogo(height: 88),
              const SizedBox(height: 12),
              Text(
                'YettiQanot',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _version == null ? 'v—' : 'v$_version',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const SizedBox(height: 18),
              ListTile(
                title: Text(l10n.t('privacyPolicy')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final scope = _AppSettingsScope.of(context);
                  Navigator.of(context).push(
                    PrivacyPolicyScreen.materialRoute(
                      riderApi: scope.riderApi,
                      onAuthLost: scope.onRiderSignedOut,
                      appBarTitle: l10n.t('privacyPolicy'),
                      documentTypeCandidates: const [
                        'privacy_policy_user',
                        'privacy_policy',
                      ],
                    ),
                  );
                },
              ),
              ListTile(
                title: Text(l10n.t('userAgreement')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final scope = _AppSettingsScope.of(context);
                  Navigator.of(context).push(
                    PrivacyPolicyScreen.materialRoute(
                      riderApi: scope.riderApi,
                      onAuthLost: scope.onRiderSignedOut,
                      appBarTitle: l10n.t('userAgreement'),
                      documentTypeCandidates: const [
                        'user_terms',
                        'terms_of_service',
                        'user_agreement',
                      ],
                    ),
                  );
                },
              ),
              const Spacer(),
              Text(
                l10n.t('weOnSocial'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: () => _open('https://t.me/YettiQanot_taxibot'),
                    icon: FaIcon(
                      FontAwesomeIcons.telegram,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton(
                    onPressed: () => _open(
                      'https://www.instagram.com/yettiqanot?igsh=a2x4a21uaGxqeTZ5&utm_source=qr',
                    ),
                    icon: FaIcon(
                      FontAwesomeIcons.instagram,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {},
                  child: Text(l10n.t('rate')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  String _localeLabel(AppLocalizations l10n, Locale locale) {
    if (locale.languageCode == 'ru') return 'Русский';
    if (locale.languageCode == 'uz' && locale.countryCode == 'Cyrl') {
      return 'Ўзбекча';
    }
    return "O'zbekcha";
  }

  String _themeLabel(AppLocalizations l10n, ThemeMode mode) {
    return mode == ThemeMode.dark ? l10n.t('dark') : l10n.t('light');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scope = _AppSettingsScope.of(context);
    final theme = Theme.of(context);

    Widget row({
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      return ListTile(
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
    }

    Widget card(List<Widget> children) {
      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(children: children),
      );
    }

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('settings'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              card([
                row(
                  title: l10n.t('appLanguage'),
                  subtitle: _localeLabel(l10n, scope.locale),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const LanguageSettingsScreen(),
                      ),
                    );
                  },
                ),
                row(
                  title: l10n.t('theme'),
                  subtitle: _themeLabel(l10n, scope.themeMode),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ThemeSelectScreen(),
                      ),
                    );
                  },
                ),
                row(
                  title: l10n.t('deleteAccount'),
                  subtitle: '',
                  onTap: () {
                    showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      backgroundColor: theme.colorScheme.surface,
                      builder: (ctx) {
                        return SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.t('attention'),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.t('deleteAccountConfirm'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.hintColor,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.tonal(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(),
                                        child: Text(l10n.t('yes')),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: FilledButton.tonal(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(),
                                        child: Text(l10n.t('no')),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class ThemeSelectScreen extends StatelessWidget {
  const ThemeSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scope = _AppSettingsScope.of(context);
    final theme = Theme.of(context);

    Widget option(ThemeMode mode, String label) {
      final selected = scope.themeMode == mode;
      return ListTile(
        title: Text(label),
        trailing: Icon(
          Icons.check_circle,
          color: selected ? const Color(0xFFFFD400) : theme.disabledColor,
        ),
        onTap: () async {
          await scope.setThemeMode(mode);
        },
      );
    }

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('chooseTheme'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              option(ThemeMode.light, l10n.t('light')),
              option(ThemeMode.dark, l10n.t('dark')),
            ],
          ),
        ),
      ),
    );
  }
}

class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scope = _AppSettingsScope.of(context);
    final theme = Theme.of(context);

    Widget option(Locale locale, String label) {
      final selected =
          scope.locale.languageCode == locale.languageCode &&
          scope.locale.countryCode == locale.countryCode;
      return ListTile(
        title: Text(label),
        trailing: Icon(
          Icons.check_circle,
          color: selected ? const Color(0xFFFFD400) : theme.disabledColor,
        ),
        onTap: () async {
          await scope.setLocale(locale);
        },
      );
    }

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('appLanguage'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              option(const Locale('uz'), "O'zbekcha"),
              option(const Locale('uz', 'Cyrl'), 'Ўзбекча'),
              option(const Locale('ru'), 'Русский'),
            ],
          ),
        ),
      ),
    );
  }
}

class DeleteAccountScreen extends StatelessWidget {
  const DeleteAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.t('deleteAccount'),
            style: theme.textTheme.titleLarge,
          ),
        ),
      ),
    );
  }
}

class BecomeDriverScreen extends StatelessWidget {
  const BecomeDriverScreen({super.key});

  static const _botUrl = 'https://t.me/YettiQanot_Haydovchibot';

  Future<void> _openBot() async {
    final uri = Uri.parse(_botUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('notRegisteredTitle'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 22),
                  Text(
                    l10n.t('notRegisteredTitle'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.t('notRegisteredBody'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.hintColor,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _openBot,
                      icon: const Icon(Icons.send),
                      label: Text(l10n.t('registerViaTelegram')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _botUrl,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(l10n.t('back')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedPlace {
  const _SavedPlace({
    required this.id,
    required this.address,
    required this.name,
    required this.houseNumber,
    required this.entrance,
    required this.note,
    this.latLng,
  });

  final String id;
  final String address;
  final String name;
  final String houseNumber;
  final String entrance;
  final String note;
  final LatLng? latLng;

  Map<String, dynamic> toJson() => {
    'id': id,
    'address': address,
    'name': name,
    'houseNumber': houseNumber,
    'entrance': entrance,
    'note': note,
    'lat': latLng?.latitude,
    'lng': latLng?.longitude,
  };

  static _SavedPlace fromJson(Map<String, dynamic> j) {
    final lat = (j['lat'] as num?)?.toDouble();
    final lng = (j['lng'] as num?)?.toDouble();
    return _SavedPlace(
      id: (j['id'] as String?) ?? '',
      address: (j['address'] as String?) ?? '',
      name: (j['name'] as String?) ?? '',
      houseNumber: (j['houseNumber'] as String?) ?? '',
      entrance: (j['entrance'] as String?) ?? '',
      note: (j['note'] as String?) ?? '',
      latLng: (lat != null && lng != null) ? LatLng(lat, lng) : null,
    );
  }
}

class MyPlacesScreen extends StatefulWidget {
  const MyPlacesScreen({super.key});

  @override
  State<MyPlacesScreen> createState() => _MyPlacesScreenState();
}

class _MyPlacesScreenState extends State<MyPlacesScreen> {
  static const _prefsKey = 'saved_places_v1';

  List<_SavedPlace> _places = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      if (mounted) {
        setState(() {
          _places = const [];
          _loading = false;
        });
      }
      return;
    }
    try {
      final list = (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(_SavedPlace.fromJson)
          .toList();
      if (mounted) {
        setState(() {
          _places = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _places = const [];
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(_places.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> _openNewAddress({String? presetName}) async {
    final created = await Navigator.of(context).push<_SavedPlace>(
      MaterialPageRoute(
        builder: (_) => NewAddressScreen(presetName: presetName),
      ),
    );
    if (created == null) return;
    setState(() => _places = [..._places, created]);
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openNewAddress(),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('myPlaces'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.t('myPlacesSubtitle'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: Text(l10n.t('addHomeAddress')),
                trailing: const Icon(Icons.add),
                onTap: () =>
                    _openNewAddress(presetName: l10n.t('addHomeAddress')),
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(l10n.t('addWorkAddress')),
                trailing: const Icon(Icons.add),
                onTap: () =>
                    _openNewAddress(presetName: l10n.t('addWorkAddress')),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        itemCount: _places.length,
                        itemBuilder: (_, i) {
                          final p = _places[i];
                          return ListTile(
                            leading: const Icon(Icons.place_outlined),
                            title: Text(p.name.isEmpty ? p.address : p.name),
                            subtitle: p.name.isEmpty ? null : Text(p.address),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NewAddressScreen extends StatefulWidget {
  const NewAddressScreen({super.key, this.presetName});

  final String? presetName;

  @override
  State<NewAddressScreen> createState() => _NewAddressScreenState();
}

class _NewAddressScreenState extends State<NewAddressScreen> {
  final _address = TextEditingController();
  final _name = TextEditingController();
  final _house = TextEditingController();
  final _entrance = TextEditingController();
  final _note = TextEditingController();

  LatLng? _latLng;

  @override
  void initState() {
    super.initState();
    final preset = widget.presetName;
    if (preset != null && preset.isNotEmpty) _name.text = preset;
  }

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _house.dispose();
    _entrance.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _canCreate => _address.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    InputDecoration deco(String hint, {Widget? prefixIcon}) => InputDecoration(
      hintText: hint,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: theme.colorScheme.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('newAddress'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _address,
                readOnly: false,
                onChanged: (_) => setState(() {}),
                decoration: deco(
                  l10n.t('enterAddress'),
                  prefixIcon: const Icon(
                    Icons.circle,
                    color: Color(0xFFFFD400),
                    size: 14,
                  ),
                ),
                onTap: () async {
                  final picked = await Navigator.of(context).push<PickedPlace>(
                    MaterialPageRoute(
                      builder: (_) =>
                          DestinationMapPickerScreen(initialCenter: _latLng),
                    ),
                  );
                  if (picked == null) return;
                  setState(() {
                    _latLng = picked.latLng;
                    _address.text = picked.address;
                  });
                },
              ),
              const SizedBox(height: 12),
              TextField(controller: _name, decoration: deco(l10n.t('name'))),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _house,
                      decoration: deco(l10n.t('houseNumber')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _entrance,
                      decoration: deco(l10n.t('entrance')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: _note, decoration: deco(l10n.t('note'))),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _canCreate
                      ? () {
                          final created = _SavedPlace(
                            id: DateTime.now().microsecondsSinceEpoch
                                .toString(),
                            address: _address.text.trim(),
                            name: _name.text.trim(),
                            houseNumber: _house.text.trim(),
                            entrance: _entrance.text.trim(),
                            note: _note.text.trim(),
                            latLng: _latLng,
                          );
                          Navigator.of(context).pop(created);
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF6B6B6B),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(l10n.t('create')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatSomInt(int value) {
  final s = value.abs().toString();
  final out = StringBuffer();
  var count = 0;
  for (var i = s.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 == 0) out.write(' ');
    out.write(s[i]);
    count++;
  }
  return out.toString().split('').reversed.join();
}

String _tripHistoryStatusLabel(AppLocalizations l10n, String raw) {
  final s = raw.toUpperCase().trim();
  if (s.isEmpty) return l10n.t('statusUnknown');
  if (s == 'FINISHED' || s == 'DONE' || s == 'COMPLETED') {
    return l10n.t('statusFinished');
  }
  if (s == 'CANCELLED' ||
      s == 'CANCELED' ||
      s.contains('CANCELLED') ||
      s.contains('CANCELED')) {
    return l10n.t('statusCancelled');
  }
  if (s == 'STARTED' || s == 'IN_PROGRESS' || s == 'INPROGRESS') {
    return l10n.t('statusInProgress');
  }
  if (s == 'ARRIVED') return l10n.t('statusArrived');
  if (s == 'WAITING') return l10n.t('statusOnTheWay');
  if (s == 'SEARCHING' || s == 'NEW' || s == 'PENDING' || s == 'CREATED') {
    return l10n.t('statusSearching');
  }
  return l10n.t('statusUnknown');
}

class TripHistoryScreen extends StatefulWidget {
  const TripHistoryScreen({super.key});

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  TripHistoryRepository? _repo;
  StreamSubscription<List<RiderTripHistoryItem>>? _historySub;
  final ScrollController _scrollController = ScrollController();

  List<RiderTripHistoryItem> _items = const [];
  bool _loading = true;
  String? _error;
  bool _loadMoreBusy = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollNearEnd);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final api = _AppSettingsScope.of(context).riderApi;
      final repo = TripHistoryRepository(api);
      _repo = repo;
      _historySub = repo.watchHistory().listen((items) {
        if (!mounted) return;
        setState(() => _items = items);
      });
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollNearEnd);
    _scrollController.dispose();
    final sub = _historySub;
    _historySub = null;
    if (sub != null) unawaited(sub.cancel());
    _repo?.dispose();
    super.dispose();
  }

  void _onScrollNearEnd() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 280) return;
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    final repo = _repo;
    if (repo == null || _loadMoreBusy || !repo.hasNextPage || _loading) {
      return;
    }
    setState(() => _loadMoreBusy = true);
    try {
      await repo.loadMore();
    } on RiderApiException catch (_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).t('tripHistoryError'))),
      );
    } catch (_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).t('tripHistoryError'))),
      );
    } finally {
      if (mounted) setState(() => _loadMoreBusy = false);
    }
  }

  Future<void> _refresh() async {
    if (!ApiConfig.isConfigured) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).t('apiNotConfigured');
        _items = const [];
      });
      return;
    }

    final repo = _repo;
    if (repo == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await repo.refresh();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
    } on RiderApiException catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final friendly = e.code == 'api_not_configured'
          ? l10n.t('apiNotConfigured')
          : e.statusCode == 404
              ? l10n.t('tripHistoryUnavailable')
              : l10n.t('tripHistoryError');
      setState(() {
        _loading = false;
        _error = (e.statusCode == 404 || e.code == 'api_not_configured')
            ? friendly
            : (e.message.isNotEmpty ? e.message : friendly);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).t('tripHistoryError');
      });
    }
  }

  /// Route line for list tiles; `null` = omit (no placeholder text).
  String? _routeSubtitle(RiderTripHistoryItem item) {
    final a = item.pickupLabel?.trim();
    final b = item.dropLabel?.trim();
    final hasA = a != null && a.isNotEmpty;
    final hasB = b != null && b.isNotEmpty;
    if (!hasA && !hasB) return null;
    if (!hasA) return b;
    if (!hasB) return a;
    return '$a → $b';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localeTag = _intlLocaleTagFor(Localizations.localeOf(context));

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('tripHistory'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.t('tripHistorySubtitle'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.cloud_off_outlined,
                                    size: 48,
                                    color: theme.hintColor,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  const SizedBox(height: 20),
                                  FilledButton(
                                    onPressed: _refresh,
                                    child: Text(l10n.t('retry')),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _items.isEmpty
                            ? Center(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 16),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.route_outlined,
                                        size: 52,
                                        color: theme.hintColor,
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        l10n.t('tripHistoryEmpty'),
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodyLarge
                                            ?.copyWith(color: theme.hintColor),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _refresh,
                                child: ListView.separated(
                                  controller: _scrollController,
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(bottom: 24),
                                  itemCount: _items.length +
                                      ((_repo?.hasNextPage ?? false) ||
                                              _loadMoreBusy
                                          ? 1
                                          : 0),
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    if (i >= _items.length) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Center(
                                          child: SizedBox(
                                            height: 28,
                                            width: 28,
                                            child: _loadMoreBusy
                                                ? const CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ),
                                      );
                                    }
                                    final item = _items[i];
                                    final when = item.occurredAt;
                                    final dateStr = when == null
                                        ? '—'
                                        : DateFormat.yMMMd(localeTag)
                                            .add_Hm()
                                            .format(when);
                                    final statusLabel =
                                        _tripHistoryStatusLabel(l10n, item.status);
                                    final fareStr = item.fareSom == null
                                        ? null
                                        : '${_formatSomInt(item.fareSom!)} so‘m';
                                    final routeLine = _routeSubtitle(item);
                                    final distanceM = item.distanceMeters;
                                    final showDistance = distanceM != null &&
                                        distanceM > 0;
                                    return Material(
                                      color: theme.colorScheme
                                          .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(16),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(16),
                                        onTap: () {
                                          final scope =
                                              _AppSettingsScope.of(context);
                                          final status =
                                              item.status.trim().toUpperCase();
                                          final Widget screen;
                                          if (status == 'FINISHED') {
                                            screen = TripFinishedPriceScreen(
                                              riderApi: scope.riderApi,
                                              tripId: item.id,
                                              inAppNotificationStore:
                                                  scope.inAppNotificationStore,
                                            );
                                          } else {
                                            screen = TripHistoryDetailScreen(
                                              riderApi: scope.riderApi,
                                              tripId: item.id,
                                            );
                                          }
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) => screen,
                                            ),
                                          );
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      dateStr,
                                                      style: theme.textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  if (fareStr != null)
                                                    Text(
                                                      fareStr,
                                                      style: theme.textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              if (routeLine != null) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  routeLine,
                                                  style: theme
                                                      .textTheme.bodyMedium,
                                                ),
                                              ],
                                              if (showDistance) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  l10n
                                                      .t(
                                                          'tripHistoryDistanceMeters')
                                                      .replaceAll(
                                                    '{n}',
                                                    '$distanceM',
                                                  ),
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: theme.hintColor,
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 8),
                                              Text(
                                                statusLabel,
                                                style: theme
                                                    .textTheme.labelMedium
                                                    ?.copyWith(
                                                  color: theme.hintColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickupUiState {
  const _PickupUiState({
    this.pickupIsCustom = false,
    this.locating = false,
    this.loadingPickupAddress = true,
    this.pickupLine1 = '—',
    this.pickupLine2 = '',
  });

  final bool pickupIsCustom;
  final bool locating;
  final bool loadingPickupAddress;
  final String pickupLine1;
  final String pickupLine2;

  _PickupUiState copyWith({
    bool? pickupIsCustom,
    bool? locating,
    bool? loadingPickupAddress,
    String? pickupLine1,
    String? pickupLine2,
  }) {
    return _PickupUiState(
      pickupIsCustom: pickupIsCustom ?? this.pickupIsCustom,
      locating: locating ?? this.locating,
      loadingPickupAddress: loadingPickupAddress ?? this.loadingPickupAddress,
      pickupLine1: pickupLine1 ?? this.pickupLine1,
      pickupLine2: pickupLine2 ?? this.pickupLine2,
    );
  }
}

/// Ride-ordering sheet state. Notify with [_PickupMapScreenState._notifyRideUi]
/// so the map layer is not rebuilt on every price/loading tick.
class _RideSheetState {
  PickedPlace? destination;
  String? pendingRequestId;
  String? pendingTripId;
  bool estimateReady = false;
  int? serverEstimatedPriceSom;
  bool quoteBusy = false;
  bool rideBusy = false;
  bool waitingForDriver = false;
  bool routingBusy = false;
  double? distanceMeters;
  bool nativeRideOrderingUnavailable = false;

  /// Backend anti-abuse: true while the rider is temporarily blocked from
  /// creating new requests (HTTP 403 `abuse_blocked` from
  /// `POST /v1/rider/requests`). The flag is set strictly from a server
  /// response — we never derive it client-side — and cleared only after a
  /// retry succeeds.
  bool blockedFromRequests = false;

  /// Server-provided message for the blocked screen (already localized by
  /// the API). Falls back to `riderBlockedBody` when the body is empty.
  String? blockedMessage;

  /// Seconds remaining returned alongside `abuse_blocked`, captured at the
  /// time of the response. Treated as a UX hint only; the server stays the
  /// authoritative source — every Retry hits `POST /v1/rider/requests`.
  int? blockedRetryAfterSeconds;

  /// Wall-clock when [blockedRetryAfterSeconds] was captured, used to drive
  /// a visual countdown without trusting the device clock for unblocking.
  DateTime? blockedAt;
}

class DestinationMapPickerScreen extends StatefulWidget {
  const DestinationMapPickerScreen({super.key, this.initialCenter});

  final LatLng? initialCenter;

  @override
  State<DestinationMapPickerScreen> createState() =>
      _DestinationMapPickerScreenState();
}

class _DestinationMapPickerScreenState extends State<DestinationMapPickerScreen>
    with SingleTickerProviderStateMixin {
  final MapController _controller = MapController();
  final ReverseGeocodingService _reverseGeocodingService =
      ReverseGeocodingService();

  late LatLng _center =
      widget.initialCenter ?? const LatLng(41.311081, 69.240562);

  bool _loadingAddress = true;
  String _addressLine1 = '—';
  String _addressLine2 = '';

  int _revToken = 0;
  String? _acceptLanguage;

  late final AnimationController _pinAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    reverseDuration: const Duration(milliseconds: 170),
  );
  late final Animation<double> _pinLift = CurvedAnimation(
    parent: _pinAnim,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  bool _mapMoving = false;
  Timer? _destGeocodeDebounce;

  @override
  void initState() {
    super.initState();
    _reverseGeocode(_center);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _acceptLanguage = Localizations.localeOf(context).toLanguageTag();
  }

  @override
  void dispose() {
    _destGeocodeDebounce?.cancel();
    _pinAnim.dispose();
    super.dispose();
  }

  void _scheduleDestReverseGeocode() {
    _destGeocodeDebounce?.cancel();
    _destGeocodeDebounce = Timer(const Duration(milliseconds: 650), () {
      _reverseGeocode(_center);
    });
  }

  void _setMapMoving(bool moving) {
    if (_mapMoving == moving) return;
    _mapMoving = moving;
    if (moving) {
      _pinAnim.forward();
    } else {
      _pinAnim.reverse();
    }
  }

  Future<void> _reverseGeocode(LatLng p) async {
    final token = ++_revToken;
    // Keep the last good address while loading to avoid flicker.
    if (!mounted) return;
    setState(() => _loadingAddress = true);

    try {
      final place = await _reverseGeocodingService.reverseGeocode(
        p,
        acceptLanguage: _acceptLanguage,
        requestTimeout: const Duration(seconds: 10),
      );
      if (!mounted || token != _revToken) return;
      final trimmed = place.trim();
      final idx = trimmed.indexOf(',');
      final line1 = idx == -1 ? trimmed : trimmed.substring(0, idx).trim();
      final line2 = idx == -1 ? '' : trimmed.substring(idx + 1).trim();
      setState(() {
        _loadingAddress = false;
        _addressLine1 = line1.isEmpty ? '—' : line1;
        _addressLine2 = line2;
      });
    } catch (_) {
      if (!mounted || token != _revToken) return;
      setState(() {
        _loadingAddress = false;
        // Keep last known address (if any).
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final doneAddress = _addressLine1 == '—'
        ? l10n.t('addressNotFound')
        : (_addressLine2.isEmpty
              ? _addressLine1
              : '$_addressLine1, $_addressLine2');

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: MapPremiumDefaults.initialZoom,
              minZoom: MapPremiumDefaults.minZoom,
              maxZoom: MapPremiumDefaults.maxZoom,
              backgroundColor: MapPremiumTheme.mapCanvasBackground,
              cameraConstraint: const CameraConstraint.unconstrained(),
              interactionOptions: kAppMapInteractionOptions,
              onPositionChanged: (pos, hasGesture) {
                _center = pos.center;
                if (hasGesture) _setMapMoving(true);
              },
              onMapEvent: (event) {
                final userDragMove = event is MapEventMove &&
                    event.source != MapEventSource.mapController;
                if (event is MapEventMoveStart ||
                    event is MapEventRotateStart ||
                    event is MapEventFlingAnimationStart ||
                    userDragMove ||
                    event is MapEventFlingAnimation) {
                  _setMapMoving(true);
                }
                // Debounce reverse-geocode: only when movement ends.
                if (event is MapEventMoveEnd ||
                    event is MapEventFlingAnimationEnd) {
                  _setMapMoving(false);
                  _scheduleDestReverseGeocode();
                }
              },
            ),
            children: [
              const AppOsmTileLayer(),
            ],
          ),
          const MinimalMapAttribution(),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topLeft,
                child: _RoundIconButton(
                  icon: Icons.arrow_back,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Align(
                alignment: Alignment.topCenter,
                child: Text(
                  l10n.t('swipeToMoveMap'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.60),
                  ),
                ),
              ),
            ),
          ),

          // Center pin (grey)
          IgnorePointer(
            child: Center(
              child: AnimatedBuilder(
                animation: _pinLift,
                builder: (context, child) {
                  final t = _pinLift.value;
                  return Transform.translate(
                    offset: Offset(0, -12 * t),
                    child: Transform.scale(scale: 1.0 + 0.04 * t, child: child),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: theme.shadowColor.withValues(alpha: 0.26),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.flag,
                        size: 30,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Container(
                      width: 4,
                      height: 18,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Container(
                      width: 24,
                      height: 7,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.32),
                            blurRadius: 14,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom sheet
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: theme.shadowColor.withValues(alpha: 0.16),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.t('destinationAddress'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.flag,
                            size: 22,
                            color: theme.colorScheme.onSurface,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_addressLine2.isNotEmpty)
                                  Text(
                                    _addressLine2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.60),
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                Text(
                                  _loadingAddress
                                      ? '…'
                                      : (_addressLine1 == '—'
                                            ? l10n.t('addressNotFound')
                                            : _addressLine1),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFD400),
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () {
                            Navigator.of(context).pop(
                              PickedPlace(
                                latLng: _center,
                                address: doneAddress,
                              ),
                            );
                          },
                          child: Text(l10n.t('done')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: const CircleBorder(),
      elevation: 6,
      shadowColor: theme.shadowColor,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Center(child: Icon(icon, color: theme.colorScheme.onSurface)),
        ),
      ),
    );
  }
}

class _MapCircleButton extends StatelessWidget {
  const _MapCircleButton({required this.onTap, this.icon, this.child})
    : assert(icon != null || child != null, 'Provide icon or child');

  final IconData? icon;
  final Widget? child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: theme.shadowColor,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: 0.55),
              width: 1,
            ),
          ),
          child: Center(
            child: child ?? Icon(icon, color: theme.colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

/// Replaces the order sheet's price + primary-button area when the backend
/// returns `abuse_blocked` (HTTP 403) on `POST /v1/rider/requests`.
///
/// The panel is server-driven: the message and (optional) seconds-until-retry
/// come straight from the API response, and the only way to clear it is to
/// hit the same endpoint again via the Retry button. The countdown is a
/// visual hint that ticks down locally — we never compute or trust it as
/// the unblock decision; tapping Retry always asks the server.
class _BlockedFromRequestsPanel extends StatefulWidget {
  const _BlockedFromRequestsPanel({
    required this.message,
    required this.retryAfterSeconds,
    required this.blockedAt,
    required this.busy,
    required this.onRetry,
    required this.l10n,
    required this.theme,
  });

  final String? message;
  final int? retryAfterSeconds;
  final DateTime? blockedAt;
  final bool busy;
  final VoidCallback onRetry;
  final AppLocalizations l10n;
  final ThemeData theme;

  @override
  State<_BlockedFromRequestsPanel> createState() =>
      _BlockedFromRequestsPanelState();
}

class _BlockedFromRequestsPanelState extends State<_BlockedFromRequestsPanel> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _maybeStartTicker();
  }

  @override
  void didUpdateWidget(covariant _BlockedFromRequestsPanel old) {
    super.didUpdateWidget(old);
    if (old.retryAfterSeconds != widget.retryAfterSeconds ||
        old.blockedAt != widget.blockedAt) {
      _ticker?.cancel();
      _maybeStartTicker();
    }
  }

  void _maybeStartTicker() {
    if (widget.retryAfterSeconds == null || widget.blockedAt == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_remainingSeconds() <= 0) {
        _ticker?.cancel();
        _ticker = null;
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }

  int _remainingSeconds() {
    final at = widget.blockedAt;
    final s = widget.retryAfterSeconds;
    if (at == null || s == null) return 0;
    final elapsed = DateTime.now().difference(at).inSeconds;
    final left = s - elapsed;
    return left < 0 ? 0 : left;
  }

  String _formatRemaining(int seconds) {
    if (seconds <= 0) return '0:00';
    final m = (seconds ~/ 60).toString();
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final l10n = widget.l10n;
    final message = (widget.message?.trim().isNotEmpty ?? false)
        ? widget.message!.trim()
        : l10n.t('riderBlockedBody');
    final remaining = _remainingSeconds();
    final hasCountdown =
        widget.retryAfterSeconds != null && widget.blockedAt != null;
    final retryDisabled = widget.busy;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.block,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.t('riderBlockedTitle'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    if (hasCountdown) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 16,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.t('riderBlockedTryAgainIn').replaceFirst(
                                  '{time}',
                                  _formatRemaining(remaining),
                                ),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: PressScale(
              enabled: !retryDisabled,
              child: FilledButton.icon(
                onPressed: retryDisabled ? null : widget.onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                icon: widget.busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh),
                label: Text(l10n.t('riderBlockedRetry')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenScaffold extends StatelessWidget {
  const _FullScreenScaffold({required this.title, required this.body});

  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: body),
    );
  }
}

class _CenteredCard extends StatelessWidget {
  const _CenteredCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.primaryActionText,
    this.onPrimaryAction,
    this.secondaryActionText,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? primaryActionText;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionText;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(icon, size: 44, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (primaryActionText != null || secondaryActionText != null)
                    const SizedBox(height: 16),
                  if (primaryActionText != null)
                    FilledButton(
                      onPressed: onPrimaryAction,
                      child: Text(primaryActionText!),
                    ),
                  if (secondaryActionText != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: onSecondaryAction,
                      child: Text(secondaryActionText!),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
