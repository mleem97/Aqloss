import 'package:aqloss/l10n/l10n.dart';
import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_provider.dart';
import 'package:aqloss/plugins/plugin_api.dart';
import 'package:aqloss/plugins/plugin_registry.dart';
import 'package:aqloss/providers/player_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MediaServerScreen extends ConsumerWidget {
  const MediaServerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(mediaServerProvider);
    final cs = Theme.of(context).colorScheme;
    if (MediaQuery.sizeOf(context).width < 700) {
      // Phones: one pane with an instance selector instead of the sidebar.
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 2),
            child: Row(
              children: [
                Icon(
                  Icons.dns_outlined,
                  size: 16,
                  color: cs.onSurface.withValues(alpha: 0.4),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    value: state.selectedId,
                    hint: Text(tr('mediaserver.title')),
                    items: [
                      for (final instance in state.instances)
                        DropdownMenuItem(
                          value: instance.id,
                          child: Text(
                            instance.name.isEmpty
                                ? instance.url
                                : instance.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (id) {
                      if (id != null) {
                        ref
                            .read(mediaServerProvider.notifier)
                            .selectInstance(id);
                      }
                    },
                  ),
                ),
                IconButton(
                  tooltip: tr('mediaserver.add'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _AddInstanceDialog(),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.3)),
          Expanded(child: _ContentPane(state: state)),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 300, child: _InstancePanel(state: state)),
        Container(width: 1, color: cs.outlineVariant.withValues(alpha: 0.3)),
        Expanded(child: _ContentPane(state: state)),
      ],
    );
  }
}

class _InstancePanel extends ConsumerWidget {
  final MediaServerState state;
  const _InstancePanel({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('mediaserver.title'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('mediaserver.add'),
                icon: const Icon(Icons.add_rounded, size: 18),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const _AddInstanceDialog(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: state.instances.length,
            itemBuilder: (context, index) {
              final instance = state.instances[index];
              final health = state.healthOf(instance.id);
              final selected = state.selectedId == instance.id;
              return _InstanceTile(
                instance: instance,
                health: health,
                selected: selected,
                onTap: () => ref
                    .read(mediaServerProvider.notifier)
                    .selectInstance(instance.id),
                onRemove: () => ref
                    .read(mediaServerProvider.notifier)
                    .removeInstance(instance.id),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _InstanceTile extends StatelessWidget {
  final MediaServerInstance instance;
  final MediaServerHealth health;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _InstanceTile({
    required this.instance,
    required this.health,
    required this.selected,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = switch (health) {
      MediaServerHealth.online => const Color(0xFF4CAF50),
      MediaServerHealth.offline => const Color(0xFFFF9800),
      MediaServerHealth.unauthorized => const Color(0xFFE53935),
      MediaServerHealth.unknown => cs.onSurface.withValues(alpha: 0.3),
    };
    final subtitle = health == MediaServerHealth.online
        ? '${instance.knownAlbumCount} · ${instance.knownTrackCount}'
        : trFill('mediaserver.unavailable', {
            'count': '${instance.knownTrackCount}',
          });
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? cs.onSurface.withValues(alpha: 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      instance.name.isEmpty ? instance.url : instance.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: cs.onSurface.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 16,
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: cs.onSurface.withValues(alpha: 0.35),
                ),
                onSelected: (_) => onRemove(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(tr('mediaserver.remove')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContentPane extends ConsumerWidget {
  final MediaServerState state;
  const _ContentPane({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final instance = state.selected;
    if (instance == null) {
      return _Message(
        icon: Icons.dns_outlined,
        title: tr('mediaserver.empty'),
        subtitle: tr('mediaserver.empty_hint'),
      );
    }
    final health = state.healthOf(instance.id);
    if (health == MediaServerHealth.offline) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        title: tr('mediaserver.offline'),
        subtitle: trFill('mediaserver.unavailable', {
          'count': '${state.unavailableCount}',
        }),
        action: TextButton(
          onPressed: () =>
              ref.read(mediaServerProvider.notifier).refreshHealth(),
          child: Text(tr('updates.check')),
        ),
      );
    }
    if (health == MediaServerHealth.unauthorized) {
      return _Message(
        icon: Icons.lock_outline_rounded,
        title: tr('mediaserver.unauthorized'),
      );
    }
    if (state.album != null) {
      return _AlbumTracks(state: state);
    }
    if (state.loading && state.albums.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.6),
        ),
      );
    }
    if (state.albums.isEmpty) {
      return _Message(
        icon: Icons.album_outlined,
        title: tr('library.empty'),
        subtitle: state.error ?? tr('mediaserver.empty_hint'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: state.albums.length,
      itemBuilder: (context, index) {
        final album = state.albums[index];
        return ListTile(
          dense: true,
          leading: _Cover(url: album.coverUrl, size: 38),
          title: Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.onSurface.withValues(alpha: 0.85),
            ),
          ),
          subtitle: Text(
            album.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ),
          trailing: Text(
            '${album.trackCount}',
            style: TextStyle(
              fontSize: 10.5,
              color: cs.onSurface.withValues(alpha: 0.3),
            ),
          ),
          onTap: () => ref.read(mediaServerProvider.notifier).openAlbum(album),
        );
      },
    );
  }
}

class _AlbumTracks extends ConsumerWidget {
  final MediaServerState state;
  const _AlbumTracks({required this.state});

  void _play(WidgetRef ref, int index) {
    final queue = [for (final t in state.tracks) t.toTrack()];
    if (queue.isEmpty) return;
    ref
        .read(playerProvider.notifier)
        .loadWithQueue(queue[index], queue, atIndex: index);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final album = state.album!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(
            children: [
              _Cover(url: album.coverUrl, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        color: cs.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                    Text(
                      album.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurface.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('library.play_all'),
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: () => _play(ref, 0),
              ),
              IconButton(
                tooltip: tr('sidebar.library'),
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () =>
                    ref.read(mediaServerProvider.notifier).closeAlbum(),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.tracks.isEmpty
              ? Center(
                  child: Text(
                    state.error ?? tr('library.empty'),
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: state.tracks.length,
                  itemBuilder: (context, index) {
                    final track = state.tracks[index];
                    return ListTile(
                      dense: true,
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      subtitle: Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: cs.onSurface.withValues(alpha: 0.4),
                        ),
                      ),
                      onTap: () => _play(ref, index),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  final String? url;
  final double size;
  const _Cover({required this.url, required this.size});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget fallback() => Container(
      width: size,
      height: size,
      color: cs.onSurface.withValues(alpha: 0.06),
      child: Icon(
        Icons.music_note_rounded,
        size: size * 0.45,
        color: cs.onSurface.withValues(alpha: 0.3),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: url == null
          ? fallback()
          : Image.network(
              url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback(),
            ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  const _Message({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: cs.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurface.withValues(alpha: 0.35),
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 8), action!],
        ],
      ),
    );
  }
}

class _AddInstanceDialog extends ConsumerStatefulWidget {
  const _AddInstanceDialog();

  @override
  ConsumerState<_AddInstanceDialog> createState() => _AddInstanceDialogState();
}

class _AddInstanceDialogState extends ConsumerState<_AddInstanceDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  MediaServerKind _kind = MediaServerKind.subsonic;
  String? _pluginId;
  bool _busy = false;
  String? _error;

  List<PluginManifest> get _luaPlugins => PluginRegistry
      .instance
      .loadedManifests
      .where((manifest) => manifest.type == PluginType.lua)
      .toList();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(mediaServerProvider.notifier)
        .addInstance(
          kind: _kind,
          name: _name.text.trim(),
          url: _url.text.trim(),
          username: _user.text.trim(),
          password: _pass.text,
          pluginId: _pluginId,
        );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = ref.read(mediaServerProvider).error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(tr('mediaserver.add')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<MediaServerKind>(
              segments: [
                for (final kind in MediaServerKind.values)
                  ButtonSegment(value: kind, label: Text(kind.label)),
              ],
              selected: {_kind},
              onSelectionChanged: (selection) =>
                  setState(() => _kind = selection.first),
            ),
            const SizedBox(height: 14),
            if (_kind == MediaServerKind.plugin) ...[
              DropdownButtonFormField<String>(
                initialValue: _pluginId,
                decoration: InputDecoration(
                  labelText: tr('plugins.install_title'),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                items: [
                  for (final plugin in _luaPlugins)
                    DropdownMenuItem(
                      value: plugin.id,
                      child: Text(plugin.name),
                    ),
                ],
                onChanged: (value) => setState(() => _pluginId = value),
              ),
              const SizedBox(height: 10),
            ],
            _field(_url, tr('mediaserver.url'), 'https://'),
            _field(_name, tr('mediaserver.name')),
            _field(_user, tr('mediaserver.username')),
            _field(_pass, tr('mediaserver.password'), '', true),
            if (_kind == MediaServerKind.jellyfin)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  tr('mediaserver.jellyfin_hint'),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: cs.onSurface.withValues(alpha: 0.4),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 11, color: Colors.redAccent),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('integrations.cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.6),
                )
              : Text(tr('integrations.sign_in')),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, [
    String? hint,
    bool obscure = false,
  ]) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
