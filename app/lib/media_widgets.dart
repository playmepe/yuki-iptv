// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';

class Cover extends StatelessWidget {
  const Cover({super.key, required this.url, required this.icon});

  final String url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(child: Icon(icon, size: 32)),
    );
    if (url.isEmpty) return fallback;
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.title,
    required this.cover,
    required this.icon,
    required this.onTap,
    this.subtitle = '',
    this.progress = 0,
    this.done = false,
  });

  final String title;
  final String subtitle;
  final String cover;
  final IconData icon;
  final double progress;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              Cover(url: cover, icon: icon),
              if (done)
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(Icons.check_circle, size: 20),
                ),
            ]),
          ),
          if (progress > 0) LinearProgressIndicator(value: progress),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              ],
            ),
          ),
        ]),
        // Au-dessus de l'image, pour que le focus reste visible.
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ),
      ]),
    );
  }
}

/// Grille qui charge la suite en approchant de la fin.
class PagedGrid<T> extends StatefulWidget {
  const PagedGrid({
    super.key,
    required this.load,
    required this.itemBuilder,
    this.pageSize,
    this.aspectRatio = 0.6,
  });

  final Future<List<T>> Function(int offset) load;

  /// null : tout est chargé en une fois.
  final int? pageSize;
  final double aspectRatio;
  final Widget Function(BuildContext context, List<T> items, int index)
      itemBuilder;

  @override
  State<PagedGrid<T>> createState() => _PagedGridState<T>();
}

class _PagedGridState<T> extends State<PagedGrid<T>> {
  final List<T> _items = [];
  bool _loading = false;
  bool _done = false;
  int _offset = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    _loading = true;
    try {
      final page = await widget.load(_offset);
      if (!mounted) return;
      final size = widget.pageSize;
      setState(() {
        _items.addAll(page);
        _offset += size ?? page.length;
        _done = size == null || page.isEmpty;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() => _error = null);
    _next();
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      if (_error != null) return ErrorRetry(message: _error!, onRetry: _retry);
      if (_done) return const Center(child: Text('Rien à afficher'));
      return const Center(child: CircularProgressIndicator());
    }
    return Column(children: [
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.all(8),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180,
            childAspectRatio: widget.aspectRatio,
          ),
          itemCount: _items.length,
          itemBuilder: (context, index) {
            if (index >= _items.length - 12 && _error == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _next();
              });
            }
            return widget.itemBuilder(context, _items, index);
          },
        ),
      ),
      if (_error != null)
        ListTile(
          title: Text(_error!),
          trailing: TextButton(
            onPressed: _retry,
            child: const Text('Réessayer'),
          ),
        ),
    ]);
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
          ]),
        ),
      );
}

/// Champ de recherche ; [onSubmit] reçoit '' quand il est vidé.
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: TextField(
          controller: _controller,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Rechercher',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Effacer',
              onPressed: () {
                _controller.clear();
                widget.onSubmit('');
              },
              icon: const Icon(Icons.clear),
            ),
          ),
          onSubmitted: (value) => widget.onSubmit(value.trim()),
        ),
      );
}
