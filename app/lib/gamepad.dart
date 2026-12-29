// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gamepads/gamepads.dart';

final bool isDesktop = Platform.isWindows || Platform.isLinux;

enum PadCommand {
  up,
  down,
  left,
  right,
  activate,
  back,
  home,
  previousService,
  nextService,
  previousTrack,
  nextTrack,
  playPause,
  favorite,
  volumeUp,
  volumeDown,
  seekBack,
  seekForward,
  equalizer,
}

/// Permet à une partie de l'écran de traiter une commande avant les autres.
/// [onCommand] renvoie true si la commande est traitée.
class PadHandler extends StatelessWidget {
  const PadHandler({super.key, required this.onCommand, required this.child});

  final bool Function(PadCommand command) onCommand;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Pilote l'interface avec une manette sur Windows et Linux.
///
/// Sur Android, le système transforme déjà la manette en touches.
class GamepadNavigator extends StatefulWidget {
  const GamepadNavigator({
    super.key,
    required this.onCommand,
    required this.child,
    this.events,
  });

  final ValueChanged<PadCommand> onCommand;
  final Widget child;

  /// Remplace la vraie manette dans les tests.
  final Stream<NormalizedGamepadEvent>? events;

  @override
  State<GamepadNavigator> createState() => _GamepadNavigatorState();
}

class _GamepadNavigatorState extends State<GamepadNavigator> {
  static const _buttons = {
    GamepadButton.dpadUp: PadCommand.up,
    GamepadButton.dpadDown: PadCommand.down,
    GamepadButton.dpadLeft: PadCommand.left,
    GamepadButton.dpadRight: PadCommand.right,
    GamepadButton.a: PadCommand.activate,
    GamepadButton.b: PadCommand.back,
    GamepadButton.x: PadCommand.playPause,
    GamepadButton.y: PadCommand.favorite,
    GamepadButton.leftBumper: PadCommand.previousService,
    GamepadButton.rightBumper: PadCommand.nextService,
    GamepadButton.start: PadCommand.playPause,
    GamepadButton.back: PadCommand.home,
    GamepadButton.leftStick: PadCommand.equalizer,
  };

  /// Commande pour une valeur négative, puis positive.
  static const _axes = {
    GamepadAxis.leftStickX: (PadCommand.left, PadCommand.right),
    GamepadAxis.leftStickY: (PadCommand.down, PadCommand.up),
    GamepadAxis.rightStickX: (PadCommand.seekBack, PadCommand.seekForward),
    GamepadAxis.rightStickY: (PadCommand.volumeDown, PadCommand.volumeUp),
    GamepadAxis.leftTrigger: (null, PadCommand.previousTrack),
    GamepadAxis.rightTrigger: (null, PadCommand.nextTrack),
  };

  static const _repeated = {
    PadCommand.up,
    PadCommand.down,
    PadCommand.left,
    PadCommand.right,
    PadCommand.volumeUp,
    PadCommand.volumeDown,
    PadCommand.seekBack,
    PadCommand.seekForward,
  };

  StreamSubscription<NormalizedGamepadEvent>? _subscription;
  final _held = <Object, PadCommand>{};
  Timer? _repeat;

  @override
  void initState() {
    super.initState();
    final events =
        widget.events ?? (isDesktop ? Gamepads.normalizedEvents : null);
    _subscription = events?.listen(_onEvent, onError: (Object _) {});
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _repeat?.cancel();
    super.dispose();
  }

  void _onEvent(NormalizedGamepadEvent event) {
    final button = event.button;
    final axis = event.axis;
    if (button != null) {
      _hold(button, event.value > 0.5 ? _buttons[button] : null);
    } else if (axis != null) {
      final commands = _axes[axis];
      if (commands == null) return;
      // Deux seuils : un stick tenu à la limite ne déclenche pas en boucle.
      final threshold = _held.containsKey(axis) ? 0.35 : 0.6;
      _hold(
        axis,
        event.value > threshold
            ? commands.$2
            : event.value < -threshold
                ? commands.$1
                : null,
      );
    }
  }

  void _hold(Object input, PadCommand? command) {
    if (_held[input] == command) return;
    _repeat?.cancel();
    if (command == null) {
      _held.remove(input);
      return;
    }
    _held[input] = command;
    _run(command);
    if (_repeated.contains(command)) {
      _repeat = Timer(
        const Duration(milliseconds: 400),
        () => _repeat = Timer.periodic(
          const Duration(milliseconds: 120),
          (_) => _run(command),
        ),
      );
    }
  }

  void _run(PadCommand command) {
    // Sous Linux, la manette est lue même quand une autre fenêtre est active.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    // Affiche l'élément sélectionné, comme avec un clavier.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;

    final focus = FocusManager.instance.primaryFocus;
    final focused = focus?.context;
    if (focused != null) {
      var handled = false;
      focused.visitAncestorElements((element) {
        final ancestor = element.widget;
        if (ancestor is PadHandler) handled = ancestor.onCommand(command);
        return !handled;
      });
      if (handled) return;
    }
    switch (command) {
      case PadCommand.up:
        focus?.focusInDirection(TraversalDirection.up);
      case PadCommand.down:
        focus?.focusInDirection(TraversalDirection.down);
      case PadCommand.left:
        focus?.focusInDirection(TraversalDirection.left);
      case PadCommand.right:
        focus?.focusInDirection(TraversalDirection.right);
      case PadCommand.activate:
        if (focused != null) {
          Actions.maybeInvoke(focused, const ActivateIntent());
        }
      default:
        widget.onCommand(command);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
