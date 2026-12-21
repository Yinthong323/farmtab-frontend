import 'package:flutter/material.dart';

import '../../services/layer_service.dart';
import '../../services/mask_edit_service.dart';
import 'growth_style.dart';
import 'mask_editor_page.dart';

// ─────────────────────────────────────────────────────────────
// "Modify Green Mask" photo list for one shelf (admins only,
// ENABLE_MASK_EDITOR). Tab "Active cycles" / "Past cycles"; every
// photo a daily record uses, per layer and cycle, with its tag:
// Edited (a manual mask is in use) or Draft.
// ─────────────────────────────────────────────────────────────

enum _Filter { all, edited, draft }

class MaskPhotoListPage extends StatefulWidget {
  final Map<String, dynamic> shelf;

  const MaskPhotoListPage({super.key, required this.shelf});

  @override
  State<MaskPhotoListPage> createState() => _MaskPhotoListPageState();
}

class _MaskPhotoListPageState extends State<MaskPhotoListPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = ['active', 'past'];

  final MaskEditService _service = MaskEditService();
  late final TabController _tabController;

  final Map<String, Map<String, dynamic>> _data = {};
  final Map<String, String> _errors = {};
  final Set<String> _loading = {};

  _Filter _filter = _Filter.all;

  int get _siteId => widget.shelf['site_id'] as int;
  int get _shelfId => widget.shelf['id'] as int;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() => Future.wait(_tabs.map(_load));

  Future<void> _load(String tab) async {
    setState(() {
      _loading.add(tab);
      _errors.remove(tab);
    });

    try {
      final data = await _service.getPhotos(
        siteId: _siteId,
        shelfId: _shelfId,
        tab: tab,
      );

      if (!mounted) return;
      setState(() {
        _data[tab] = data;
        _loading.remove(tab);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errors[tab] = e.toString().replaceFirst('Exception: ', '');
        _loading.remove(tab);
      });
    }
  }

  bool _keep(Map<String, dynamic> photo) {
    switch (_filter) {
      case _Filter.all:
        return true;
      case _Filter.edited:
        return photo['tag'] == 'EDITED';
      case _Filter.draft:
        return photo['draft_edit_id'] != null;
    }
  }

  Future<void> _open(
    Map<String, dynamic> layer,
    List<Map<String, dynamic>> photos,
    int index,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MaskEditorPage(
          siteId: _siteId,
          shelfId: _shelfId,
          startIndex: index,
          photos: [
            for (final p in photos)
              MaskEditorPhoto(
                layerId: layer['layer_id'] as int,
                imageId: p['image_id'] as int,
                layerCode: layer['code'] as String,
                day: p['day'] as int?,
              ),
          ],
        ),
      ),
    );

    // An edit may have been saved or reverted meanwhile
    if (mounted) _loadAll();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final shelfName = (widget.shelf['name'] ?? '').toString();

    return Scaffold(
      backgroundColor: GrowthColors.page,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Modify Green Mask',
              style: GrowthStyle.text(size: 16, weight: FontWeight.w800),
            ),
            if (shelfName.isNotEmpty)
              Text(
                shelfName,
                style: GrowthStyle.text(
                  size: 12,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded, color: GrowthColors.accentStrong),
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: GrowthColors.accentStrong,
          unselectedLabelColor: GrowthColors.muted,
          indicatorColor: GrowthColors.accent,
          labelStyle: GrowthStyle.text(size: 13.5, weight: FontWeight.w700),
          tabs: [
            Tab(text: 'Active cycles${_countLabel('active')}'),
            Tab(text: 'Past cycles${_countLabel('past')}'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [for (final tab in _tabs) _buildTab(tab)],
      ),
    );
  }

  String _countLabel(String tab) {
    final data = _data[tab];
    if (data == null) return '';

    int photos = 0;
    for (final layer in (data['layers'] as List)) {
      for (final cycle in ((layer as Map)['cycles'] as List)) {
        photos += ((cycle as Map)['photos'] as List).length;
      }
    }
    return ' ($photos)';
  }

  Widget _buildTab(String tab) {
    final data = _data[tab];

    if (data == null) {
      if (_errors[tab] != null) return _message(_errors[tab]!, retry: () => _load(tab));
      return const Center(child: CircularProgressIndicator(color: GrowthColors.accent));
    }

    final layers = (data['layers'] as List)
        .map((l) => Map<String, dynamic>.from(l as Map))
        .toList();

    final children = <Widget>[_buildFilters()];
    int shown = 0;

    for (final layer in layers) {
      final cycles = (layer['cycles'] as List)
          .map((c) => Map<String, dynamic>.from(c as Map))
          .toList();

      for (final cycle in cycles) {
        final photos = (cycle['photos'] as List)
            .map((p) => Map<String, dynamic>.from(p as Map))
            .where(_keep)
            .toList();

        if (photos.isEmpty) continue;
        shown += photos.length;

        children.add(_buildCycle(layer, cycle, photos));
      }
    }

    if (shown == 0) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 40),
        child: _message(
          _filter == _Filter.all
              ? (tab == 'active'
                  ? 'No photos in growing cycles yet.'
                  : 'No photos in harvested or aborted cycles.')
              : 'No photos match this filter.',
        ),
      ));
    }

    return RefreshIndicator(
      color: GrowthColors.accent,
      onRefresh: () => _load(tab),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
        children: children,
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        children: [
          for (final f in _Filter.values)
            ChoiceChip(
              label: Text(switch (f) {
                _Filter.all => 'All photos',
                _Filter.edited => 'Edited',
                _Filter.draft => 'Has a draft',
              }),
              selected: _filter == f,
              selectedColor: GrowthColors.accentSoft,
              onSelected: (_) => setState(() => _filter = f),
            ),
        ],
      ),
    );
  }

  Widget _buildCycle(
    Map<String, dynamic> layer,
    Map<String, dynamic> cycle,
    List<Map<String, dynamic>> photos,
  ) {
    final status = cycle['status'] as String;
    final edited = photos.where((p) => p['tag'] == 'EDITED').length;

    final statusPill = switch (status) {
      'ACTIVE' => GrowthStyle.pill('Growing', GrowthColors.accentStrong, GrowthColors.accentSoft),
      'HARVESTED' => GrowthStyle.pill('Harvested', GrowthColors.amber, GrowthColors.amberSoft),
      _ => GrowthStyle.pill('Aborted', GrowthColors.red, GrowthColors.redSoft),
    };

    final dates = cycle['end_date'] == null
        ? 'From ${maskDate(cycle['transplant_date'])}'
        : '${maskDate(cycle['transplant_date'])} \u2013 ${maskDate(cycle['end_date'])}';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: GrowthStyle.card(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                layer['code'] as String,
                style: GrowthStyle.text(size: 15, weight: FontWeight.w800),
              ),
              statusPill,
              Text(
                '$dates  \u00B7  ${photos.length} photo${photos.length == 1 ? '' : 's'}'
                '${edited > 0 ? '  \u00B7  $edited edited' : ''}',
                style: GrowthStyle.text(size: 12.5, color: GrowthColors.body),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (int i = 0; i < photos.length; i++)
                _buildThumb(photos[i], () => _open(layer, photos, i)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThumb(Map<String, dynamic> photo, VoidCallback onTap) {
    // The overlay of what the app uses (edit or automatic)
    final path = (photo['overlay_url'] ?? photo['image_url']) as String;
    final media = MediaQuery.of(context);
    final decodeWidth = (150 * media.devicePixelRatio).round();

    return SizedBox(
      width: 150,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: Image.network(
                  LayerService.imageUrl(path),
                  key: ValueKey(path),
                  fit: BoxFit.cover,
                  cacheWidth: decodeWidth,
                  errorBuilder: (context, error, stack) => Container(
                    color: GrowthColors.line,
                    alignment: Alignment.center,
                    child: const Icon(Icons.broken_image_outlined, color: GrowthColors.muted),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Day ${photo['day']}',
                  style: GrowthStyle.text(size: 12.5, weight: FontWeight.w800),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    maskDate(photo['date'], withYear: false),
                    overflow: TextOverflow.ellipsis,
                    style: GrowthStyle.text(size: 11.5, color: GrowthColors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Flexible(
                  child: Text(
                    '${maskThousands(photo['pixels'])} px',
                    overflow: TextOverflow.ellipsis,
                    style: GrowthStyle.text(size: 11.5, color: GrowthColors.body),
                  ),
                ),
                if (photo['tag'] != null) ...[
                  const SizedBox(width: 6),
                  maskTag(photo['tag'] as String?),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {VoidCallback? retry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: GrowthStyle.text(size: 13.5, color: GrowthColors.body),
            ),
            if (retry != null) ...[
              const SizedBox(height: 12),
              ElevatedButton(
                style: GrowthStyle.softButton,
                onPressed: retry,
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
