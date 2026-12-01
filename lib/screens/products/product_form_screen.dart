import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

// ─── Dummy categories ─────────────────────────────────────────────────────────
const _kCategories = [
  (id: 'c1', name: 'Makanan'),
  (id: 'c2', name: 'Minuman'),
  (id: 'c3', name: 'Camilan'),
];

// ─── Screen ───────────────────────────────────────────────────────────────────

class ProductFormScreen extends StatefulWidget {
  final Product? product;
  final void Function(Product) onSave;
  final void Function(String id)? onDelete;

  const ProductFormScreen({
    super.key,
    this.product,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costPriceCtrl = TextEditingController();

  String? _imagePath;
  String? _categoryId;
  List<VariantGroup> _variantGroups = [];
  List<AddOn> _addOns = [];

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _nameCtrl.text = p.name;
      _descCtrl.text = p.description;
      _priceCtrl.text = p.price.toStringAsFixed(0);
      _costPriceCtrl.text =
          p.costPrice > 0 ? p.costPrice.toStringAsFixed(0) : '';
      _imagePath = p.imageUrl;
      _categoryId = p.categoryId;
      _variantGroups = p.variantGroups
          .map((g) => VariantGroup(
                id: g.id,
                name: g.name,
                required: g.required,
                options: g.options
                    .map((o) => VariantOption(
                          id: o.id,
                          name: o.name,
                          extraPrice: o.extraPrice,
                          extraCost: o.extraCost,
                        ))
                    .toList(),
              ))
          .toList();
      _addOns = p.addOns
          .map((a) => AddOn(
              id: a.id, name: a.name, price: a.price, costPrice: a.costPrice))
          .toList();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _costPriceCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      maxHeight: 1080,
      imageQuality: 85,
    );
    if (file != null) {
      setState(() => _imagePath = file.path);
    }
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final price =
        double.tryParse(_priceCtrl.text.replaceAll('.', '').trim()) ?? 0;

    if (name.isEmpty || desc.isEmpty || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama, deskripsi, dan harga wajib diisi'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    widget.onSave(Product(
      id: widget.product?.id ?? _newId(),
      name: name,
      description: desc,
      price: price,
      costPrice: double.tryParse(
              _costPriceCtrl.text.replaceAll('.', '').trim()) ??
          0,
      imageUrl: _imagePath,
      categoryId: _categoryId,
      variantGroups: _variantGroups,
      addOns: _addOns,
      emoji: widget.product?.emoji,
    ));
    Navigator.pop(context);
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: const Text('Hapus Produk',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: Text(
          'Yakin ingin menghapus "${_nameCtrl.text.trim()}"?',
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal',
                style: TextStyle(color: AppColors.subtle)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onDelete?.call(widget.product!.id);
              Navigator.pop(context);
            },
            child: const Text('Hapus',
                style: TextStyle(
                    color: Color(0xFFB91C1C),
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.primary, size: 20),
        ),
        title: Text(_isEdit ? 'Edit Produk' : 'Tambah Produk',
            style: const TextStyle(
                color: AppColors.primary,
                fontSize: 17,
                fontWeight: FontWeight.w600)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Image – card dengan padding ────────────────────
                  _ImageArea(
                    imagePath: _imagePath,
                    onTap: _pickImage,
                  ),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Informasi Produk ───────────────────────
                        _sectionLabel('Informasi Produk'),
                        const SizedBox(height: 12),
                        AppTextField(
                          label: 'Nama Produk',
                          hint: 'cth. Beef Burger',
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          label: 'Deskripsi',
                          hint: 'Deskripsi singkat produk',
                          controller: _descCtrl,
                          maxLines: 3,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          label: 'Harga',
                          hint: '0',
                          controller: _priceCtrl,
                          prefixText: 'Rp ',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          textInputAction: TextInputAction.done,
                        ),

                        const SizedBox(height: 28),

                        // ── Kategori ───────────────────────────────
                        _sectionLabel('Kategori'),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _kCategories.map((c) {
                            final active = _categoryId == c.id;
                            return _Chip(
                              label: c.name,
                              selected: active,
                              onTap: () => setState(() =>
                                  _categoryId = active ? null : c.id),
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 28),

                        // ── Varian ─────────────────────────────────
                        _sectionHeader('Varian',
                            onAdd: () => setState(() =>
                                _variantGroups.add(VariantGroup(
                                  id: _newId(),
                                  name: '',
                                  options: [],
                                )))),
                        const SizedBox(height: 12),
                        if (_variantGroups.isEmpty)
                          _EmptyHint('Belum ada varian')
                        else
                          ..._variantGroups.asMap().entries.map((e) =>
                              _VariantGroupSection(
                                group: e.value,
                                onRemoveGroup: () => setState(
                                    () => _variantGroups.removeAt(e.key)),
                                onAddOption: () => setState(() =>
                                    e.value.options.add(VariantOption(
                                        id: _newId(), name: ''))),
                                onRemoveOption: (i) => setState(
                                    () => e.value.options.removeAt(i)),
                                onChanged: () => setState(() {}),
                              )),

                        const SizedBox(height: 28),

                        // ── Add-on ─────────────────────────────────
                        _sectionHeader('Add-on',
                            onAdd: () => setState(() => _addOns.add(
                                AddOn(id: _newId(), name: '', price: 0)))),
                        const SizedBox(height: 12),
                        if (_addOns.isEmpty)
                          _EmptyHint('Belum ada add-on')
                        else
                          ..._addOns.asMap().entries.map((e) =>
                              _AddOnRow(
                                addOn: e.value,
                                onRemove: () => setState(
                                    () => _addOns.removeAt(e.key)),
                                onChanged: () => setState(() {}),
                              )),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom buttons ─────────────────────────────────────────
          Container(
            color: AppColors.background,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              children: [
                AppButton(
                  label: _isEdit ? 'Simpan Perubahan' : 'Tambah Produk',
                  onPressed: _save,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Hapus Produk',
                    prefixIcon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    onPressed: _confirmDelete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Layout helpers ────────────────────────────────────────────────────────

  Widget _sectionLabel(String text) => Text(text,
      style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.primary));

  Widget _sectionHeader(String text, {required VoidCallback onAdd}) => Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary)),
          ),
          AppIconButton(
            icon: Icons.add,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.xs,
            onPressed: onAdd,
          ),
        ],
      );
}

// ─── Image Area ───────────────────────────────────────────────────────────────

class _ImageArea extends StatelessWidget {
  final String? imagePath;
  final VoidCallback onTap;

  const _ImageArea({this.imagePath, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = imagePath != null && imagePath!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 180,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasImage ? _loadedImage() : _placeholder(),
        ),
      ),
    );
  }

  Widget _loadedImage() {
    // Local file path from image_picker
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          imagePath!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Image.network(
            imagePath!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _placeholder(),
          ),
        ),
        // Tap-to-change overlay
        Positioned(
          right: 10,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.55),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.edit_outlined, color: Colors.white, size: 14),
                SizedBox(width: 4),
                Text('Ganti',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _placeholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.add_photo_alternate_outlined,
              color: AppColors.subtle, size: 24),
        ),
        const SizedBox(height: 10),
        const Text('Tambah Foto Produk',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.subtle)),
        const SizedBox(height: 4),
        const Text('Pilih dari galeri',
            style: TextStyle(fontSize: 12, color: AppColors.border)),
      ],
    );
  }
}

// ─── Chip ─────────────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 14,
                fontWeight:
                    selected ? FontWeight.w600 : FontWeight.w400,
                color:
                    selected ? Colors.white : AppColors.onBackground)),
      ),
    );
  }
}

// ─── Empty hint ───────────────────────────────────────────────────────────────

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13, color: AppColors.border)),
      );
}

// ─── Variant Group Section ────────────────────────────────────────────────────

class _VariantGroupSection extends StatelessWidget {
  final VariantGroup group;
  final VoidCallback onRemoveGroup;
  final VoidCallback onAddOption;
  final void Function(int) onRemoveOption;
  final VoidCallback onChanged;

  const _VariantGroupSection({
    required this.group,
    required this.onRemoveGroup,
    required this.onAddOption,
    required this.onRemoveOption,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: nama varian + wajib chip + hapus
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Nama Varian',
                  hint: 'cth. Ukuran, Level Pedas',
                  controller:
                      TextEditingController(text: group.name)
                        ..selection = TextSelection.fromPosition(
                            TextPosition(offset: group.name.length)),
                  size: AppTextFieldSize.sm,
                  onChanged: (v) {
                    group.name = v;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Column(
                children: [
                  const SizedBox(height: 18), // align with field
                  GestureDetector(
                    onTap: () {
                      group.required = !group.required;
                      onChanged();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: group.required
                            ? AppColors.primary
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: group.required
                                ? AppColors.primary
                                : AppColors.border),
                      ),
                      child: Text('Wajib',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: group.required
                                  ? Colors.white
                                  : AppColors.subtle)),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              Column(
                children: [
                  const SizedBox(height: 18),
                  AppIconButton(
                    icon: Icons.close,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.xs,
                    onPressed: onRemoveGroup,
                  ),
                ],
              ),
            ],
          ),

          if (group.options.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 10),
          ],

          // Options
          ...group.options.asMap().entries.map((e) {
            final opt = e.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    flex: 5,
                    child: AppTextField(
                      label: 'Pilihan ${e.key + 1}',
                      hint: 'cth. Medium',
                      controller:
                          TextEditingController(text: opt.name)
                            ..selection =
                                TextSelection.fromPosition(TextPosition(
                                    offset: opt.name.length)),
                      size: AppTextFieldSize.sm,
                      onChanged: (v) {
                        opt.name = v;
                        onChanged();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: AppTextField(
                      label: 'Harga Tambah',
                      hint: '0',
                      prefixText: '+Rp ',
                      controller: TextEditingController(
                          text: opt.extraPrice > 0
                              ? opt.extraPrice.toStringAsFixed(0)
                              : '')
                        ..selection = TextSelection.fromPosition(
                            TextPosition(
                                offset: (opt.extraPrice > 0
                                        ? opt.extraPrice.toStringAsFixed(0)
                                        : '')
                                    .length)),
                      size: AppTextFieldSize.sm,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                      onChanged: (v) {
                        opt.extraPrice = double.tryParse(v) ?? 0;
                        onChanged();
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: AppIconButton(
                      icon: Icons.close,
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.xs,
                      onPressed: () => onRemoveOption(e.key),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Add option
          const SizedBox(height: 4),
          GestureDetector(
            onTap: onAddOption,
            child: Row(
              children: const [
                Icon(Icons.add_rounded, size: 16, color: AppColors.subtle),
                SizedBox(width: 6),
                Text('Tambah pilihan',
                    style: TextStyle(
                        fontSize: 13, color: AppColors.subtle)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Add-on Row ───────────────────────────────────────────────────────────────

class _AddOnRow extends StatelessWidget {
  final AddOn addOn;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  const _AddOnRow(
      {required this.addOn,
      required this.onRemove,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            flex: 5,
            child: AppTextField(
              label: 'Nama Add-on',
              hint: 'cth. Extra Keju',
              controller: TextEditingController(text: addOn.name)
                ..selection = TextSelection.fromPosition(
                    TextPosition(offset: addOn.name.length)),
              size: AppTextFieldSize.sm,
              onChanged: (v) {
                addOn.name = v;
                onChanged();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: AppTextField(
              label: 'Harga',
              hint: '0',
              prefixText: 'Rp ',
              controller: TextEditingController(
                  text: addOn.price > 0
                      ? addOn.price.toStringAsFixed(0)
                      : '')
                ..selection = TextSelection.fromPosition(
                    TextPosition(
                        offset: (addOn.price > 0
                                ? addOn.price.toStringAsFixed(0)
                                : '')
                            .length)),
              size: AppTextFieldSize.sm,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) {
                addOn.price = double.tryParse(v) ?? 0;
                onChanged();
              },
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: AppIconButton(
              icon: Icons.delete_outline_rounded,
              variant: AppButtonVariant.danger,
              size: AppButtonSize.xs,
              onPressed: onRemove,
            ),
          ),
        ],
      ),
    );
  }
}
