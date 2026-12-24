import 'package:flutter/material.dart';
import '../models/models.dart';

class AddonsScreen extends StatefulWidget {
  final List<InstalledAddon> addons;
  final List<CloudRepository> repositories;
  final bool streamingMode;
  final bool syncing;
  final VoidCallback onToggleStreamingMode;
  final Future<String> Function(String url) onInstallUrl;
  final Future<void> Function(String rawJson) onInstallRawJson;
  final Future<String> Function(InstalledAddon addon) onCheckAddon;
  final Future<void> Function() onSyncAll;
  final Future<void> Function(String id) onToggleAddon;
  final Future<void> Function(String id) onRemoveAddon;
  final Future<void> Function(String url) onAddRepository;
  final Future<void> Function(String rawJson) onAddRawRepository;
  final Future<void> Function(String repoId) onSyncRepository;
  final Future<void> Function(String repoId) onToggleRepository;
  final Future<void> Function(String repoId) onRemoveRepository;
  final Future<void> Function(String repoId, String pluginInternalName) onToggleRepoPlugin;

  const AddonsScreen({
    super.key,
    required this.addons,
    required this.repositories,
    required this.streamingMode,
    required this.syncing,
    required this.onToggleStreamingMode,
    required this.onInstallUrl,
    required this.onInstallRawJson,
    required this.onCheckAddon,
    required this.onSyncAll,
    required this.onToggleAddon,
    required this.onRemoveAddon,
    required this.onAddRepository,
    required this.onAddRawRepository,
    required this.onSyncRepository,
    required this.onToggleRepository,
    required this.onRemoveRepository,
    required this.onToggleRepoPlugin,
  });

  @override
  State<AddonsScreen> createState() => _AddonsScreenState();
}

class _AddonsScreenState extends State<AddonsScreen> {
  final _urlCtrl = TextEditingController();
  final _repoUrlCtrl = TextEditingController();
  bool _installing = false;
  bool _addingRepo = false;
  final Map<String, String> _addonCheckResults = {};
  final Set<String> _checkingIds = {};

  @override
  void dispose() {
    _urlCtrl.dispose();
    _repoUrlCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: error ? const Color(0xFF991B1B) : const Color(0xFF1E293B),
        ),
      );
  }

  Future<void> _installAddon() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      _toast('Paste a manifest.json or stremio:// URL first', error: true);
      return;
    }
    setState(() => _installing = true);
    try {
      final summary = await widget.onInstallUrl(url);
      _urlCtrl.clear();
      _toast(summary);
    } catch (e) {
      _toast('Install failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _addRepo() async {
    final url = _repoUrlCtrl.text.trim();
    if (url.isEmpty) {
      _toast('Paste a CloudStream repo.json URL first', error: true);
      return;
    }
    setState(() => _addingRepo = true);
    try {
      await widget.onAddRepository(url);
      _repoUrlCtrl.clear();
      _toast('Cloud repository added & synced!');
    } catch (e) {
      _toast('Repo error: $e', error: true);
    } finally {
      if (mounted) setState(() => _addingRepo = false);
    }
  }

  Future<void> _showPasteDialog({required bool isRepo}) async {
    final ctrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF12121C),
        title: Text(isRepo ? 'Paste CloudStream repo.json' : 'Paste manifest.json'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: InputDecoration(
            hintText: isRepo
                ? '{"name":"My Repo","manifestVersion":1,"pluginLists":["https://.../plugins.json"]}'
                : '{"name":"My Manifest","items":[...]}',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Load JSON')),
        ],
      ),
    );
    if (submitted == null || submitted.isEmpty) return;
    try {
      if (isRepo) {
        await widget.onAddRawRepository(submitted);
        _toast('Cloud repository loaded!');
      } else {
        await widget.onInstallRawJson(submitted);
        _toast('JSON manifest loaded!');
      }
    } catch (e) {
      _toast('Invalid JSON: $e', error: true);
    }
  }

  void _openRepoPluginsSheet(CloudRepository repo) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E0E16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RepoPluginsSheet(
        initialRepo: repo,
        onTogglePlugin: (internalName) => widget.onToggleRepoPlugin(repo.id, internalName),
        onSyncRepo: () => widget.onSyncRepository(repo.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Addons & Repositories'),
        actions: [
          IconButton(
            tooltip: 'Sync All Addons & Repos',
            onPressed: widget.syncing ? null : widget.onSyncAll,
            icon: widget.syncing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // 1. Streaming / Sources Mode Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: widget.streamingMode ? const Color(0xFF10B981) : Colors.white70,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.streamingMode ? 'Streaming mode is on' : 'Streaming mode is off',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.streamingMode
                                ? 'Built-in streams play first; installed addon sources appear below.'
                                : 'When you play something, you pick a source from your addons and plugins.',
                            style: const TextStyle(color: Colors.white60, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: widget.onToggleStreamingMode,
                  icon: const Icon(Icons.toggle_on_outlined),
                  label: Text(widget.streamingMode ? 'Switch to Addon Sources mode' : 'Turn Streaming mode back on'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // 2. Stremio / manifest.json Addons Section
          const Text('Add an addon', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          const Text(
            'Paste a Stremio addon link (manifest.json / stremio://), or a direct JSON catalog. Metadata addons fill Home; stream addons fill Sources; subtitle addons attach tracks to libmpv.',
            style: TextStyle(color: Colors.white60, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0E0E18),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        decoration: InputDecoration(
                          hintText: 'https://.../manifest.json',
                          prefixIcon: const Icon(Icons.link),
                          filled: true,
                          fillColor: const Color(0xFF161626),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _installing ? null : _installAddon,
                        child: _installing
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('+ Install', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _showPasteDialog(isRepo: false),
                    icon: const Icon(Icons.data_object, size: 18),
                    label: const Text('Paste raw manifest.json'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (widget.addons.isNotEmpty) ...[
            Text('Installed Addons (${widget.addons.length})', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...widget.addons.map((addon) {
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: addon.kind == 'STREMIO' ? const Color(0xFF7C3AED) : const Color(0xFF059669),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(addon.kind, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(addon.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                          Switch(value: addon.enabled, onChanged: (_) => widget.onToggleAddon(addon.id)),
                        ],
                      ),
                      if (addon.capabilities.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          children: addon.capabilities
                              .map((c) => Chip(
                                    label: Text(c.toUpperCase(), style: const TextStyle(fontSize: 10)),
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                      if (_addonCheckResults[addon.id] != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _addonCheckResults[addon.id]!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _addonCheckResults[addon.id]!.startsWith('OK') || _addonCheckResults[addon.id]!.startsWith('LOCAL')
                                ? const Color(0xFF34D399)
                                : Colors.redAccent,
                          ),
                        ),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              addon.isLocal ? 'Saved locally in app' : addon.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _checkingIds.contains(addon.id)
                                ? null
                                : () async {
                                    setState(() => _checkingIds.add(addon.id));
                                    final msg = await widget.onCheckAddon(addon);
                                    if (!mounted) return;
                                    setState(() {
                                      _checkingIds.remove(addon.id);
                                      _addonCheckResults[addon.id] = msg;
                                    });
                                    _toast(msg, error: msg.startsWith('FAIL') || msg.startsWith('ERROR'));
                                  },
                            icon: _checkingIds.contains(addon.id)
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.verified_outlined, size: 16),
                            label: const Text('Check', style: TextStyle(fontSize: 12)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () => widget.onRemoveAddon(addon.id),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],

          const SizedBox(height: 24),
          const Divider(color: Colors.white12),
          const SizedBox(height: 18),

          // 3. CloudStream-style Cloud Repositories Section (directly below Addons!)
          Row(
            children: [
              const Icon(Icons.cloud_done_outlined, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              const Text('Cloud Repositories', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'CloudStream ki tarah koi bhi repo.json / plugins.json link add karo — plugins browse, search, filter, install/remove aur sync kar sakte ho. GitHub web links automatically raw URL me convert ho jate hain.',
            style: TextStyle(color: Colors.white60, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0D111E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.25)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _repoUrlCtrl,
                        decoration: InputDecoration(
                          hintText: 'https://.../repo.json or plugins.json',
                          prefixIcon: const Icon(Icons.folder_copy_outlined),
                          filled: true,
                          fillColor: const Color(0xFF161C2E),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _addingRepo ? null : _addRepo,
                        child: _addingRepo
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('+ Add Repo', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _showPasteDialog(isRepo: true),
                    icon: const Icon(Icons.code, size: 18),
                    label: const Text('Paste raw repo.json'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Added Repositories (${widget.repositories.length})',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (widget.repositories.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF12121C),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: const Text(
                'No cloud repositories added yet. Paste a CloudStream repo.json or JSON provider repository link above.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
          ...widget.repositories.map((repo) {
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openRepoPluginsSheet(repo),
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: repo.kind == 'JSON REPO' ? const Color(0xFF059669) : const Color(0xFF0284C7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(repo.kind, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              repo.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                          ),
                          Switch(
                            value: repo.enabled,
                            onChanged: (_) => widget.onToggleRepository(repo.id),
                          ),
                        ],
                      ),
                      if (repo.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          repo.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        repo.lastError != null
                            ? 'Error: ${repo.lastError}'
                            : '${repo.plugins.length} plugin(s) • ${repo.installedCount} installed • v${repo.manifestVersion}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: repo.lastError != null ? Colors.redAccent : const Color(0xFF7DD3FC),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              repo.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white38, fontSize: 11),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _openRepoPluginsSheet(repo),
                            icon: const Icon(Icons.extension_outlined, size: 16),
                            label: const Text('Plugins', style: TextStyle(fontSize: 12)),
                          ),
                          IconButton(
                            tooltip: 'Sync repository',
                            icon: const Icon(Icons.sync, size: 20),
                            onPressed: () => widget.onSyncRepository(repo.id),
                          ),
                          IconButton(
                            tooltip: 'Remove repository',
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => widget.onRemoveRepository(repo.id),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _RepoPluginsSheet extends StatefulWidget {
  final CloudRepository initialRepo;
  final Future<void> Function(String internalName) onTogglePlugin;
  final Future<void> Function() onSyncRepo;

  const _RepoPluginsSheet({
    required this.initialRepo,
    required this.onTogglePlugin,
    required this.onSyncRepo,
  });

  @override
  State<_RepoPluginsSheet> createState() => _RepoPluginsSheetState();
}

class _RepoPluginsSheetState extends State<_RepoPluginsSheet> {
  final _searchCtrl = TextEditingController();
  late List<RepoPlugin> _plugins;
  String _filter = 'All';
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _plugins = [...widget.initialRepo.plugins];
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _statusColor(int status) => switch (status) {
        1 => const Color(0xFF10B981),
        2 => const Color(0xFFF59E0B),
        3 => const Color(0xFF38BDF8),
        _ => const Color(0xFFEF4444),
      };

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _plugins.where((p) {
      if (_filter != 'All' && !p.tvTypes.any((t) => t.toLowerCase().contains(_filter.toLowerCase()))) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = '${p.name} ${p.description} ${p.language} ${p.tvTypes.join(" ")}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(99)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.initialRepo.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Text(
                        '${_plugins.length} plugin(s) • ${widget.initialRepo.kind}',
                        style: const TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _syncing
                      ? null
                      : () async {
                          setState(() => _syncing = true);
                          await widget.onSyncRepo();
                          if (mounted) setState(() => _syncing = false);
                        },
                  icon: _syncing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search plugins...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: const Color(0xFF161624),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: ['All', 'Movie', 'TvSeries', 'Anime', 'Documentary'].map((f) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f, style: const TextStyle(fontSize: 11.5)),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                );
              }).toList(),
            ),
          ),
          if (widget.initialRepo.kind == 'CS3 REPO')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Note: Compiled .cs3 plugins run in the Android CloudStream app. JSON provider repos load streams directly into Watch all.',
                  style: TextStyle(fontSize: 11, color: Color(0xFFBAE6FD)),
                ),
              ),
            ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('No plugins match your search.', style: TextStyle(color: Colors.white54)))
                : ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final p = filtered[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 40,
                              height: 40,
                              color: const Color(0xFF1F2438),
                              child: p.iconUrl.startsWith('http')
                                  ? Image.network(p.iconUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.extension, color: Colors.white54))
                                  : const Icon(Icons.extension, color: Colors.white54),
                            ),
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: _statusColor(p.status).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  p.statusLabel,
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: _statusColor(p.status)),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            [p.language.toUpperCase(), 'v${p.version}', if (p.tvTypes.isNotEmpty) p.tvTypes.join(', '), if (p.description.isNotEmpty) p.description].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Colors.white60),
                          ),
                          trailing: p.installed
                              ? OutlinedButton(
                                  onPressed: () async {
                                    await widget.onTogglePlugin(p.internalName);
                                    if (!mounted) return;
                                    setState(() {
                                      _plugins = _plugins
                                          .map((x) => x.internalName == p.internalName ? x.copyWith(installed: false) : x)
                                          .toList();
                                    });
                                  },
                                  child: const Text('Remove', style: TextStyle(fontSize: 11.5)),
                                )
                              : FilledButton(
                                  onPressed: () async {
                                    await widget.onTogglePlugin(p.internalName);
                                    if (!mounted) return;
                                    setState(() {
                                      _plugins = _plugins
                                          .map((x) => x.internalName == p.internalName ? x.copyWith(installed: true) : x)
                                          .toList();
                                    });
                                  },
                                  child: const Text('Install', style: TextStyle(fontSize: 11.5)),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
