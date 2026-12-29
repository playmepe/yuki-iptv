// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'equalizer_panel.dart';
import 'gamepad.dart';
import 'home_page.dart';
import 'jellyfin_page.dart';
import 'login_page.dart';
import 'models.dart';
import 'music_player.dart';
import 'navidrome.dart';
import 'navidrome_page.dart';
import 'player_service.dart';
import 'playlist_dialogs.dart';
import 'welcome_page.dart';

/// Accueil, puis les services avec une barre pour passer de l'un à l'autre.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.state, required this.player});

  final AppState state;
  final PlayerService player;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// null : écran de choix.
  Service? _service;

  /// Chaque service garde sa propre navigation quand on en change.
  final _navigators = {
    for (final s in Service.values) s: GlobalKey<NavigatorState>(),
  };
  final _opened = <Service>{};

  AppState get state => widget.state;
  PlayerService get player => widget.player;

  void _select(Service? service) {
    if (service == _service) {
      // Un second appui revient à la racine du service.
      _navigators[service]?.currentState?.popUntil((route) => route.isFirst);
      return;
    }
    // La musique continue ; une vidéo s'arrête quand on quitte son service.
    final current = player.current;
    if (current != null && !current.isMusic) player.stop();
    if (service == Service.xtream) state.openIptv();
    setState(() {
      _service = service;
      if (service != null) _opened.add(service);
    });
  }

  void _back() {
    final navigator = _navigators[_service]?.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else if (_service != null) {
      _select(null);
    } else if (Platform.isAndroid) {
      SystemNavigator.pop();
    }
  }

  void _onPad(PadCommand command) {
    final root = Navigator.of(context, rootNavigator: true);
    // Faux si un lecteur ou une fenêtre recouvre les services.
    final visible = ModalRoute.of(context)?.isCurrent ?? true;
    final current = player.current;
    switch (command) {
      case PadCommand.back:
        root.maybePop();
      case PadCommand.home when visible:
        _select(null);
        _focusContent();
      case PadCommand.previousService when visible:
        _cycle(-1);
      case PadCommand.nextService when visible:
        _cycle(1);
      case PadCommand.playPause when current != null:
        player.player.playOrPause();
      case PadCommand.previousTrack when current != null:
        player.step(-1);
      case PadCommand.nextTrack when current != null:
        player.step(1);
      case PadCommand.equalizer:
        showEqualizer(context, player.equalizer);
      case PadCommand.volumeUp:
        player.changeVolume(5);
      case PadCommand.volumeDown:
        player.changeVolume(-5);
      case PadCommand.seekBack
          when current != null && current.kind != MediaKind.live:
        player.seekBy(const Duration(seconds: -10));
      case PadCommand.seekForward
          when current != null && current.kind != MediaKind.live:
        player.seekBy(const Duration(seconds: 10));
      case PadCommand.favorite when current != null:
        final client = current.reporter;
        if (client is NavidromeClient) {
          toggleStar(context, client, current.mediaId);
        }
      default:
    }
  }

  void _cycle(int offset) {
    final count = Service.values.length;
    final index = _service == null
        ? (offset > 0 ? 0 : count - 1)
        : (_service!.index + offset) % count;
    _select(Service.values[index]);
    _focusContent();
  }

  /// Sélectionne un élément du service affiché, pour continuer à la manette.
  void _focusContent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = _navigators[_service]?.currentState?.focusNode ??
          FocusScope.of(context);
      final nodes = scope.traversalDescendants
          .where((node) => node is! FocusScopeNode && node.context != null);
      if (nodes.isNotEmpty) nodes.first.requestFocus();
    });
  }

  Future<void> _logout(SourceType type) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter de ce serveur ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (player.current?.reporter != null) await player.stop();
    await state.logout(type);
  }

  Widget _root(Service service) => ListenableBuilder(
        listenable: state,
        builder: (_, __) {
          switch (service) {
            case Service.jellyfin:
              final client = state.jellyfin;
              return client == null
                  ? LoginPage(state: state, type: SourceType.jellyfin)
                  : JellyfinPage(
                      key: ObjectKey(client),
                      client: client,
                      player: player,
                      onLogout: () => _logout(SourceType.jellyfin),
                    );
            case Service.navidrome:
              final client = state.navidrome;
              return client == null
                  ? LoginPage(state: state, type: SourceType.navidrome)
                  : NavidromePage(
                      key: ObjectKey(client),
                      client: client,
                      player: player,
                      onLogout: () => _logout(SourceType.navidrome),
                    );
            case Service.xtream:
              return HomePage(state: state, player: player);
          }
        },
      );

  Widget _content() => IndexedStack(
        index: _service == null ? 0 : _service!.index + 1,
        children: [
          ExcludeFocus(
            excluding: _service != null,
            child: ListenableBuilder(
              listenable: state,
              builder: (_, __) => WelcomePage(
                accounts: {
                  if (state.jellyfin != null)
                    Service.jellyfin: 'Connecté : ${state.jellyfin!.account.name}',
                  if (state.navidrome != null)
                    Service.navidrome:
                        'Connecté : ${state.navidrome!.account.name}',
                  if (state.sources.isNotEmpty)
                    Service.xtream:
                        (state.active ?? state.sources.first).name,
                },
                onSelect: _select,
              ),
            ),
          ),
          for (final service in Service.values)
            if (_opened.contains(service))
              ExcludeFocus(
                excluding: _service != service,
                child: Navigator(
                  key: _navigators[service],
                  // Télécommande et manette peuvent rejoindre la barre.
                  routeDirectionalTraversalEdgeBehavior:
                      TraversalEdgeBehavior.parentScope,
                  onGenerateRoute: (settings) => MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => _root(service),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final index = _service == null ? 0 : _service!.index + 1;
    void onDestination(int i) => _select(i == 0 ? null : Service.values[i - 1]);

    return GamepadNavigator(
      onCommand: _onPad,
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(children: [
            if (wide && _service != null)
              NavigationRail(
                selectedIndex: index,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: onDestination,
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    label: Text('Accueil'),
                  ),
                  for (final s in Service.values)
                    NavigationRailDestination(
                      icon: Icon(s.icon),
                      label: Text(s.label),
                    ),
                ],
              ),
            // La clé garde l'état des services si la fenêtre change de taille.
            Expanded(
              key: const ValueKey('content'),
              child: Column(children: [
                Expanded(child: _content()),
                MiniPlayer(player: player),
              ]),
            ),
          ]),
        ),
        bottomNavigationBar: wide || _service == null
            ? null
            : NavigationBar(
                selectedIndex: index,
                onDestinationSelected: onDestination,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    label: 'Accueil',
                  ),
                  for (final s in Service.values)
                    NavigationDestination(icon: Icon(s.icon), label: s.label),
                ],
              ),
        ),
      ),
    );
  }
}
