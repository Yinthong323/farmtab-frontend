import 'package:flutter/material.dart';

import '../../services/layer_service.dart';
import 'growth_style.dart';

// ─────────────────────────────────────────────────────────────
// ADD LAYER (Admin only)
// Level 1-10, side (none / left / right) and an optional name.
// The server makes the code: L2-LEFT, L2-RIGHT, or L2 without a side.
// Returns the new layer, or null when cancelled.
// ─────────────────────────────────────────────────────────────

Future<Map<String, dynamic>?> showAddLayerDialog(
  BuildContext context, {
  required int siteId,
  required int shelfId,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AddLayerDialog(siteId: siteId, shelfId: shelfId),
  );
}

class _AddLayerDialog extends StatefulWidget {
  final int siteId;
  final int shelfId;

  const _AddLayerDialog({required this.siteId, required this.shelfId});

  @override
  State<_AddLayerDialog> createState() => _AddLayerDialogState();
}

class _AddLayerDialogState extends State<_AddLayerDialog> {
  final LayerService _layerService = LayerService();
  final TextEditingController _nameController = TextEditingController();

  int _level = 1;
  String? _side; // null, 'LEFT' or 'RIGHT'
  bool _isSaving = false;
  String? _error;

  String get _code => _side == null ? 'L$_level' : 'L$_level-$_side';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final layer = await _layerService.addLayer(
        siteId: widget.siteId,
        shelfId: widget.shelfId,
        level: _level,
        side: _side,
        displayName: _nameController.text,
      );

      if (!mounted) return;
      Navigator.of(context).pop(layer);
    } catch (e) {
      if (!mounted) return;

      // e.g. 409 "This shelf already has a layer L1-LEFT."
      setState(() {
        _isSaving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: GrowthStyle.text(
          size: 12.5,
          weight: FontWeight.w600,
          color: GrowthColors.body,
        ),
      ),
    );
  }

  Widget _sideChip(String label, String? value) {
    final selected = _side == value;

    return ChoiceChip(
      label: Text(
        label,
        style: GrowthStyle.text(
          size: 12.5,
          weight: FontWeight.w600,
          color: selected ? GrowthColors.accentStrong : GrowthColors.body,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: GrowthColors.page,
      selectedColor: GrowthColors.accentSoft,
      side: BorderSide(
        color: selected ? GrowthColors.accentMid : GrowthColors.line,
      ),
      onSelected: _isSaving ? null : (_) => setState(() => _side = value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          GrowthStyle.iconChip(
            Icons.add_rounded,
            GrowthColors.accentStrong,
            GrowthColors.accentSoft,
            size: 36,
          ),
          const SizedBox(width: 12),
          Text(
            'Add Layer',
            style: GrowthStyle.text(size: 17, weight: FontWeight.w800),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Level'),
              DropdownButtonFormField<int>(
                initialValue: _level,
                decoration: _inputDecoration(),
                items: [
                  for (int i = 1; i <= 10; i++)
                    DropdownMenuItem(value: i, child: Text('Level $i')),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _level = value ?? 1),
              ),
              const SizedBox(height: 16),
              _label('Side'),
              Wrap(
                spacing: 8,
                children: [
                  _sideChip('None', null),
                  _sideChip('Left', 'LEFT'),
                  _sideChip('Right', 'RIGHT'),
                ],
              ),
              const SizedBox(height: 16),
              _label('Name (optional)'),
              TextField(
                controller: _nameController,
                enabled: !_isSaving,
                maxLength: 100,
                decoration: _inputDecoration(hint: 'Default: Layer N'),
              ),
              const SizedBox(height: 4),
              Text(
                'Layer code: $_code',
                style: GrowthStyle.text(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: GrowthColors.accentStrong,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Layers cannot be renamed or removed later.',
                style: GrowthStyle.text(
                  size: 11.5,
                  weight: FontWeight.w400,
                  color: GrowthColors.muted,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: GrowthStyle.text(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: GrowthColors.red,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: GrowthStyle.text(
              size: 13.5,
              weight: FontWeight.w600,
              color: GrowthColors.body,
            ),
          ),
        ),
        ElevatedButton(
          style: GrowthStyle.primaryButton,
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  'Add Layer',
                  style: GrowthStyle.text(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({String? hint}) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      counterText: '',
      filled: true,
      fillColor: GrowthColors.page,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GrowthColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GrowthColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GrowthColors.accent),
      ),
    );
  }
}
