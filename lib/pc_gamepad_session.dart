// SPDX-License-Identifier: GPL-3.0-or-later
// Uses Device Controller session guards and the shared report pump.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'controller_model.dart';
import 'pc_gamepad_model.dart';

String pcGamepadError(Object e) => e is PlatformException
    ? e.message ?? e.code
    : e is StateError
    ? e.message.toString()
    : '$e';
typedef PcGamepadCall = Future<dynamic> Function(String, Map<String, dynamic>?);

class PcGamepadSession extends ChangeNotifier {
  final PcGamepadCall call;
  ControllerInput? input;
  ReportPump? _pump;
  Timer? _heartbeat, _monitor;
  Future<void> _transition = Future.value();
  int _epoch = 0, _session = 0;
  bool testing = false;
  bool active = false,
      busy = false,
      starting = false,
      _disposed = false,
      _checking = false;
  String message = '';
  PcGamepadSession(this.call);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool pressed(String a) {
    if (!active || input == null) return false;
    if (a == 'leftModifier' || a == 'rightModifier') {
      final usage = (input as PcKeyboardGamepadInput).modifiers[a] ?? 0;
      return usage != 0 && input!.physicalKeys.contains(usage);
    }
    return input!.value(a) > .5;
  }

  Future<void> start(PcGamepadProfile profile, {bool test = false}) {
    if (_disposed || busy || active) return _transition;
    final epoch = ++_epoch;
    busy = starting = true;
    message = '';
    testing = test;
    _notify();
    _transition = _transition.catchError((_) {}).then((_) async {
      if (_disposed || epoch != _epoch) return;
      try {
        if (test) {
          input?.removeListener(_changed);
          input?.dispose();
          input = PcKeyboardGamepadInput(profile)..addListener(_changed);
          active = true;
          return;
        }
        await call('beginControls', {'mode': 'gamepad'});
        if (_disposed || epoch != _epoch) return;
        final s = await call('getState', null);
        if (_disposed || epoch != _epoch) return;
        if (s is! Map || s['status'] != 'connected' || s['session'] is! num)
          throw StateError('Connect a receiver before starting gamepad input.');
        _session = (s['session'] as num).toInt();
        input?.removeListener(_changed);
        input?.dispose();
        input = PcKeyboardGamepadInput(profile)..addListener(_changed);
        _pump = ReportPump(
          (bytes) => call('inputState', {
            'session': _session,
            'reportId': 2,
            'bytes': bytes,
          }).then<void>((_) {}),
          (e) {
            if (epoch == _epoch) stop('Gamepad paused: ${pcGamepadError(e)}');
          },
        );
        active = true;
        _pump!.add(input!.packet());
        _heartbeat = Timer.periodic(const Duration(milliseconds: 150), (_) {
          if (active) _pump?.add(input!.packet());
        });
        _monitor = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) => _check(epoch),
        );
      } catch (e) {
        if (epoch == _epoch && !_disposed) {
          message = pcGamepadError(e);
          if (!test) await call('endControls', null).catchError((_) {});
        }
      } finally {
        starting = false;
        if (epoch == _epoch) busy = false;
        _notify();
      }
    });
    return _transition;
  }

  Future<void> _check(int epoch) async {
    if (_checking || !active) return;
    _checking = true;
    try {
      final s = await call('getState', null);
      if (epoch == _epoch &&
          active &&
          (s is! Map || s['status'] != 'connected' || s['session'] != _session))
        stop(
          'Receiver changed or disconnected. Start gamepad again when ready.',
        );
    } catch (e) {
      if (epoch == _epoch && active)
        stop('Gamepad paused: ${pcGamepadError(e)}');
    } finally {
      _checking = false;
    }
  }

  void _changed() {
    if (active) _pump?.add(input!.packet());
    _notify();
  }

  void key(int usage, bool down) {
    if (active) input?.key(usage, down);
  }

  Future<void> stop([String reason = 'Gamepad stopped.']) {
    if (_disposed || (!active && !starting && !busy)) return _transition;
    final epoch = ++_epoch;
    final wasTesting = testing;
    active = false;
    busy = true;
    _heartbeat?.cancel();
    _monitor?.cancel();
    _pump?.close();
    _pump = null;
    input?.clear();
    message = reason;
    _notify();
    _transition = _transition.catchError((_) {}).then((_) async {
      if (!wasTesting) await call('endControls', null).catchError((_) {});
      if (epoch == _epoch) busy = false;
      _notify();
    });
    return _transition;
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _heartbeat?.cancel();
    _monitor?.cancel();
    _pump?.close();
    input?.removeListener(_changed);
    input?.dispose();
    if (!testing)
      _transition
          .catchError((_) {})
          .then((_) => call('endControls', null))
          .catchError((_) {});
    super.dispose();
  }
}
