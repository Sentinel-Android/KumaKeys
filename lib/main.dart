import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'app_version.dart';
import 'branding.dart';
import 'app_settings.dart';
import 'controller_controls.dart';
import 'controller_model.dart' show OutputMode;
import 'keyboard_deck.dart';
import 'pc_gamepad.dart';
export 'keyboard_model.dart' show typingDelta, supportedText;

void registerAppLicences() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Device Controller / Eden / Citra overlay'],
      '${await rootBundle.loadString('THIRD_PARTY_NOTICES.md')}\n\n${await rootBundle.loadString('LICENSE')}',
    );
    yield LicenseEntryWithLineBreaks([
      'Skyline/Strato overlay (MPL-2.0)',
    ], await rootBundle.loadString('MPL-2.0.txt'));
    yield LicenseEntryWithLineBreaks([
      'DejaVu font (symbol fallback)',
    ], await rootBundle.loadString('DEJAVU-LICENSE.txt'));
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicences();
  final settings = AppSettings();
  await settings.load();
  runApp(ControllerApp(settings: settings, showLaunch: true));
}

class ControllerApp extends StatefulWidget {
  const ControllerApp({super.key, this.settings, this.showLaunch = false});
  final bool showLaunch;
  final AppSettings? settings;
  @override
  State<ControllerApp> createState() => _ControllerAppState();
}

class _ControllerAppState extends State<ControllerApp> {
  late final settings = widget.settings ?? AppSettings();
  @override
  void initState() {
    super.initState();
    if (!settings.loaded) unawaited(settings.load());
  }

  @override
  void dispose() {
    if (widget.settings == null) settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsScope(
    settings: settings,
    child: ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: appName,
        theme: controllerTheme(Brightness.light),
        darkTheme: controllerTheme(Brightness.dark),
        themeMode: settings.themeMode,
        builder: controllerAppBuilder,
        home: widget.showLaunch
            ? const BrandLaunch(child: ControllerScreen())
            : const ControllerScreen(),
      ),
    ),
  );
}

class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key});
  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('dev.aditusan.devicecontroller/control');
  Map<String, dynamic> state = const {};
  final keyboardKey = GlobalKey<KeyboardDeckState>();
  Timer? poll;
  bool polling = false, busy = false;
  String error = '';
  OutputMode selectedInput = OutputMode.gamepad;
  bool get isWindows => defaultTargetPlatform == TargetPlatform.windows;
  bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;
  bool get connected => state['status'] == 'connected';
  bool get active => const [
    'starting',
    'waiting',
    'advertising',
    'connecting',
    'connected',
  ].contains(state['status']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    poll = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  @override
  void dispose() {
    poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.inactive ||
        lifecycle == AppLifecycleState.paused) {
      disarm();
      channel.invokeMethod<void>('releaseAll').catchError((_) {});
    }
    if (lifecycle == AppLifecycleState.resumed) refresh();
  }

  void disarm() => keyboardKey.currentState?.releaseAll();

  Future<void> refresh() async {
    if (polling) return;
    polling = true;
    try {
      final data = await channel.invokeMapMethod<String, dynamic>('getState');
      if (!mounted) return;
      final lost = connected && data?['status'] != 'connected';
      final changedSession =
          state['session'] != null && state['session'] != data?['session'];
      final next = data ?? <String, dynamic>{};
      if (jsonEncode(state) != jsonEncode(next) && mounted) {
        final recovered =
            isWindows &&
            error.isNotEmpty &&
            error == state['advertisementError'] &&
            next['advertisementError'] == '' &&
            (next['advertisementStatus'] == 'Started' ||
                next['advertisementStatus'] ==
                    'StartedWithoutAllAdvertisementData');
        setState(() {
          if (recovered) error = '';
          state = next;
        });
      }
      if (lost || changedSession) disarm();
    } on PlatformException catch (e) {
      if (mounted) setState(() => error = e.message ?? e.code);
    } on MissingPluginException {
      if (mounted)
        setState(
          () => error =
              'The native Bluetooth bridge is unavailable on this platform.',
        );
    } finally {
      polling = false;
    }
  }

  Future<void> action(String method, [Map<String, dynamic>? args]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await channel.invokeMethod<dynamic>(method, args);
      await refresh();
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is PlatformException ? e.message ?? e.code : '$e',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editDeviceName() async {
    if (isWindows) {
      final open = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Change PC Bluetooth name'),
          content: const Text(
            'Windows manages the name advertised by this Bluetooth adapter. Open Windows settings and choose Rename this PC. Windows may require a restart; receivers may keep the old name in their saved pairing.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Open rename settings'),
            ),
          ],
        ),
      );
      if (open == true && mounted) await action('openDeviceNameSettings');
      return;
    }
    if (!isAndroid) return;
    if (active) return;
    final field = TextEditingController(
      text: state['configuredName'] as String? ?? appName,
    );
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bluetooth device name'),
        content: TextField(
          controller: field,
          maxLength: 32,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Device name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (field.text.trim().isNotEmpty)
                Navigator.pop(c, field.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null && mounted) await action('setDeviceName', {'name': name});
    Future<void>.delayed(const Duration(milliseconds: 400), field.dispose);
  }

  Future<void> copyDiagnostics() async {
    final text = await channel.invokeMethod<String>('getDiagnostics') ?? '';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Diagnostics copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final status = state['status'] as String? ?? 'idle';
    final name =
        state['deviceName'] as String? ??
        (isWindows ? 'Your PC' : 'Your phone');
    final peers = (state['pairedDevices'] as List?) ?? [];
    final windowsReady = isWindows && active && status != 'starting';
    final lastAddress = state['lastReceiverAddress'] as String? ?? '';
    final lastName = state['lastReceiverName'] as String? ?? '';
    final canResume = isWindows && !active && lastAddress.isNotEmpty;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle(),
        backgroundColor: Theme.of(context).colorScheme.surface,
        actions: [
          SettingsButton(beforeOpen: disarm),
          IconButton(
            onPressed: () => action('openBluetoothSettings'),
            icon: const Icon(Icons.settings_bluetooth),
            tooltip: 'Bluetooth settings',
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isWindows ? 1120 : 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
              children: [
                Text(
                  'Connect. Play. Create.',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connect from the receiving device’s Bluetooth settings. Use keyboard mappings or a generic gamepad with games and emulators that support them.',
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              connected
                                  ? Icons.bluetooth_connected
                                  : Icons.bluetooth,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                status.toUpperCase(),
                                style: TextStyle(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Text('KEYBOARD + GAMEPAD'),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          state['message'] as String? ??
                              'Enable the keyboard to begin.',
                        ),
                        if ((state['peerName'] as String? ?? '')
                            .isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('Receiving device: ${state['peerName']}'),
                        ],
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            isAndroid
                                ? 'Device name: ${state['configuredName'] ?? appName}'
                                : 'Windows Bluetooth name: $name',
                          ),
                          subtitle: Text(
                            isAndroid
                                ? (active
                                      ? 'Stop the controller to change its name.'
                                      : 'Used the next time the controller starts.')
                                : 'Change the advertised PC name in Windows settings.',
                          ),
                          trailing: isWindows
                              ? TextButton.icon(
                                  onPressed: busy ? null : editDeviceName,
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Rename PC'),
                                )
                              : IconButton(
                                  tooltip: 'Edit device name',
                                  onPressed: busy || (isAndroid && active)
                                      ? null
                                      : editDeviceName,
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () {
                                      disarm();
                                      action(
                                        active
                                            ? 'stop'
                                            : canResume
                                            ? 'resumeReceiver'
                                            : 'start',
                                      );
                                    },
                              icon: Icon(
                                active
                                    ? Icons.stop_circle_outlined
                                    : Icons.power_settings_new,
                              ),
                              label: Text(
                                active
                                    ? 'Stop controller'
                                    : canResume
                                    ? 'Enable & reconnect'
                                    : 'Enable controller',
                              ),
                            ),
                            if (canResume)
                              OutlinedButton.icon(
                                onPressed: busy ? null : () => action('start'),
                                icon: const Icon(Icons.power_settings_new),
                                label: const Text('Enable only'),
                              )
                            else if (isAndroid || isWindows)
                              OutlinedButton.icon(
                                onPressed:
                                    !active ||
                                        busy ||
                                        (isWindows && !windowsReady)
                                    ? null
                                    : () => action('discoverable'),
                                icon: const Icon(Icons.radar),
                                label: Text(
                                  isWindows && state['discoverable'] == true
                                      ? 'Extend discovery'
                                      : 'Make discoverable',
                                ),
                              ),
                          ],
                        ),
                        if (canResume)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              'Reconnect to ${lastName.isEmpty ? lastAddress : lastName} with 5 minutes of discovery. Enable only keeps discovery off.',
                            ),
                          ),
                        if (isWindows && state['discoverable'] == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              (state['advertisementError'] as String? ?? '')
                                      .isEmpty
                                  ? 'Discoverable for 5 minutes from the last request.'
                                  : 'Windows still reports discovery active. Stop the controller to end it.',
                            ),
                          ),
                        if (isAndroid &&
                            active &&
                            state['notificationsEnabled'] == false)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.notifications_outlined),
                            title: const Text('Running notification is hidden'),
                            subtitle: const Text(
                              'Allow notifications to see the controller status.',
                            ),
                            trailing: TextButton(
                              onPressed: () =>
                                  action('openNotificationSettings'),
                              child: const Text('Settings'),
                            ),
                          ),
                        if (busy)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: LinearProgressIndicator(),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<OutputMode>(
                  key: const ValueKey('input-tabs'),
                  segments: const [
                    ButtonSegment(
                      value: OutputMode.keyboard,
                      label: Text('Keyboard'),
                      icon: Icon(Icons.keyboard),
                    ),
                    ButtonSegment(
                      value: OutputMode.gamepad,
                      label: Text('Gamepad'),
                      icon: Icon(Icons.sports_esports),
                    ),
                  ],
                  selected: {selectedInput},
                  onSelectionChanged: (selection) {
                    if (selection.first == selectedInput) return;
                    disarm();
                    channel.invokeMethod<void>('releaseAll').catchError((_) {});
                    setState(() => selectedInput = selection.first);
                  },
                ),
                const SizedBox(height: 12),
                Visibility(
                  visible: selectedInput == OutputMode.gamepad,
                  maintainState: true,
                  child: isWindows
                      ? PcGamepadPanel(
                          connected: connected,
                          selected: selectedInput == OutputMode.gamepad,
                          onEnter: disarm,
                        )
                      : ControllerPanel(connected: connected, onEnter: disarm),
                ),
                if (selectedInput == OutputMode.keyboard)
                  KeyboardDeck(
                    key: keyboardKey,
                    connected: connected,
                    session: (state['session'] as num?)?.toInt() ?? -1,
                    sentCount: (state['sentCount'] as num?)?.toInt() ?? 0,
                  ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connect in three steps',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isAndroid
                              ? '1. Enable keyboard, then tap Make discoverable and approve the system prompt.\n2. On the receiving device, open Bluetooth → Add/Pair new device and select the name shown above. Approve pairing.\n3. Open a text field on the receiver; return here and open the keyboard.'
                              : '1. Enable controller and tap Make discoverable.\n2. On the receiver, pair the Bluetooth keyboard/controller entry for the PC name above.\n3. For a saved receiver, choose Connect on this PC. If needed, tap the saved keyboard on the receiver. A regular PC pairing alone may not include keyboard input.',
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Set the receiver’s hardware keyboard layout to English (US). Keep this app open during the test.',
                        ),
                        if (isWindows)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              'Windows may show the PC’s existing Bluetooth name. Peripheral support depends on the adapter and driver.',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (isWindows || (peers.isNotEmpty && isAndroid)) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isWindows
                                      ? 'Paired devices'
                                      : 'Reconnect to a paired device',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              if (isWindows)
                                IconButton(
                                  tooltip: 'Refresh paired devices',
                                  onPressed: windowsReady && !busy
                                      ? () => action('refreshPairedDevices')
                                      : null,
                                  icon: const Icon(Icons.refresh),
                                ),
                            ],
                          ),
                          Text(
                            isWindows
                                ? (active
                                      ? state['peerListMessage'] as String? ?? 'Reconnect from the receiving device’s saved Bluetooth entry.'
                                      : 'Enable the controller to load paired Bluetooth devices.')
                                : 'Pairing alone does not mean the keyboard is connected.',
                          ),
                          if (windowsReady &&
                              peers.isEmpty &&
                              state['peerListMessage'] !=
                                  'Loading paired Bluetooth devices…')
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text('No paired receivers found yet.'),
                            ),
                          for (final raw in peers)
                            Builder(
                              builder: (_) {
                                final p = Map<String, dynamic>.from(raw as Map);
                                final classic =
                                    isWindows && p['classicOnly'] == true;
                                final linked = isWindows && p['linked'] == true;
                                final reconnectOnReceiver =
                                    linked &&
                                    !connected &&
                                    state['inputRetryAddress'] == p['address'];
                                final pending =
                                    isWindows &&
                                    status == 'connecting' &&
                                    state['targetAddress'] == p['address'];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    p['name'] as String? ?? 'Paired device',
                                  ),
                                  subtitle: Text(
                                    isWindows && p['connected'] == true
                                        ? 'Connected for controller input'
                                        : classic
                                        ? 'Classic Bluetooth only'
                                        : reconnectOnReceiver
                                        ? 'Reconnect from this receiver’s Bluetooth settings'
                                        : linked
                                        ? 'Bluetooth linked · waiting for input'
                                        : pending
                                        ? 'Tap the saved keyboard on this receiver'
                                        : p['address'] as String? ?? '',
                                  ),
                                  trailing: reconnectOnReceiver
                                      ? const Icon(Icons.bluetooth_searching)
                                      : OutlinedButton(
                                          onPressed:
                                              !busy &&
                                                  (isWindows
                                                      ? windowsReady &&
                                                            !connected &&
                                                            !pending &&
                                                            p['connected'] !=
                                                                true
                                                      : state['status'] ==
                                                            'waiting')
                                              ? () => classic
                                                    ? action('discoverable')
                                                    : action('connect', {
                                                        'address': p['address'],
                                                      })
                                              : null,
                                          child: Text(
                                            isWindows
                                                ? (p['connected'] == true
                                                      ? 'Connected'
                                                      : classic
                                                      ? 'Pair controller'
                                                      : pending
                                                      ? 'Waiting…'
                                                      : linked && !connected
                                                      ? 'Retry input'
                                                      : 'Connect')
                                                : 'Connect',
                                          ),
                                        ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (isWindows && state['hardwareResult'] != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(state['hardwareResult'] as String),
                  ),
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      error,
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  children: [
                    if (isWindows)
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => action('checkBluetoothHardware'),
                        icon: const Icon(Icons.bluetooth_searching),
                        label: const Text('Check PC Bluetooth hardware'),
                      ),
                    if (isWindows)
                      TextButton.icon(
                        onPressed: () async {
                          try {
                            await copyDiagnostics();
                          } catch (e) {
                            if (mounted) setState(() => error = '$e');
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy diagnostics'),
                      ),
                    TextButton(
                      onPressed: () => showAboutDialog(
                        context: context,
                        applicationName: appName,
                        applicationVersion: '$appVersion · controller preview',
                        applicationIcon: const BrandLogo(size: 48),
                        children: [
                          const Text(
                            'Flutter UI · Kotlin Android Bluetooth HID · C++ Windows runner with a Windows Runtime helper. Editable controls, generic gamepad reports and keyboard mappings. Eden overlay adaptations: GPL-3.0-or-later; see the included source and notices.',
                          ),
                        ],
                      ),
                      child: const Text('About'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
