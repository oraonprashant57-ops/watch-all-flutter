import 'package:flutter/material.dart';
import '../models/models.dart';

class AddonsScreen extends StatefulWidget {
  final List<InstalledAddon> addons;
  final bool streamingMode;
  final bool syncing;
  final VoidCallback onToggleStreamingMode;
  final Future<void> Function(String url) onInstallUrl;
  final Future<void> Function(String rawJson) onInstallRawJson;
  final Future<void> Function() onSyncAll;
  final Future<void> Function(String id) onToggleAddon;
  final Future<void> Function(String id) onRemoveAddon;

  const AddonsScreen({
    super.key,
    required this.addons,
    required this.streamingMode,
    required this.syncing,
    required this.onToggleStreamingMode,
    required this.onInstallUrl,
    required this.onInstallRawJson,
    required this.onSyncAll,
    required this.onToggleAddon,
    required this.onRemoveAddon,
  });

  @override
  State<AddonsScreen> createState() => _AddonsScreenState();
}

class _AddonsScreenState extends State<AddonsScreen> {
  final _urlCtrl = TextEditingController();
  bool _installing = false;

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? const Color(0xFF991B1B) : const Color(0xFF1E293B),
      ),
    );
  }

  Future<void> _install() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      _toast('Paste a manifest.json or repo.json URL first', error: true);
      return;
    }
    setState(() => _installing = true);
    try {
      await widget.onInstallUrl(url);
      _urlCtrl.clear();
      _toast('Addon / manifest installed!');
    } catch (e) {
      _toast('Install failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _showPasteJsonDialog() async {
    final ctrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF12121C),
        title: const Text('Paste manifest.json / repo.json'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '{"name":"My Manifest","items":[...]}',
            border: OutlineInputBorder(),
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
      await widget.onInstallRawJson(submitted);
      _toast('JSON manifest loaded!');
    } catch (e) {
      _toast('Invalid JSON: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Addons & Repos'),
        actions: [
          IconButton(
            onPressed: widget.syncing ? null : widget.onSyncAll,
            icon: widget.syncing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Mode card (matching sleek dark UI)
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
          const SizedBox(height: 20),

          // Add an addon card
          const Text('Add an addon', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          const Text(
            'Paste a Stremio addon link (manifest.json / stremio://), or a repository (repo.json). Metadata addons fill Home & search; stream addons fill Sources; subtitle addons attach tracks to libmpv.',
            style: TextStyle(color: Colors.white60, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 14),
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
                        onPressed: _installing ? null : _install,
                        child: _installing
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('+ Install', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _showPasteJsonDialog,
                    icon: const Icon(Icons.data_object, size: 18),
                    label: const Text('Paste raw JSON manifest'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          Text('Installed (${widget.addons.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (widget.addons.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No addons installed yet.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
            ),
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
      ),
    );
  }
}
