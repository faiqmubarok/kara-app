import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/category.dart';
import '../../models/product.dart';
import '../../services/category_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

class ProductFormScreen extends StatefulWidget {
  /// Pass product untuk mode edit, null untuk tambah baru.
  final Product? product;
  final void Function(Product)? onSaved;
  final void Function(String id)? onDeleted;

  const ProductFormScreen({super.key, this.product, this.onSaved, this.onDeleted});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  // ── Controllers ───────────────────────────────────────────────────────────
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costPriceCtrl = TextEditingController();

  String? _imagePath;
  Uint8List? _imageBytes;
  String? _imageExt;
  String? _categoryId;
  List<VariantGroup> _variantGroups = [];
  List<AddOn> _addOns = [];

  // ── State ─────────────────────────────────────────────────────────────────
  List<Category> _categories = [];
  bool _loadingCategories = true;
  bool _saving = false;

  bool get _isEdit => widget.product != null;
  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ── Init ──────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadCategories();
    final p = widget.product;
    if (p != null) {
      _nameCtrl.text = p.name;
      _descCtrl.text = p.description;
      _priceCtrl.text = p.price.toStringAsFixed(0);
      _costPriceCtrl.text = p.costPrice > 0 ? p.costPrice.toStringAsFixed(0) : '';
      _imagePath = p.imageUrl;
      _categoryId = p.categoryId;
      _variantGroups = p.variantGroups
          .map(
            (g) => VariantGroup(
              id: g.id,
              name: g.name,
              required: g.required,
              options: g.options
                  .map(
                    (o) => VariantOption(
                      id: o.id,
                      name: o.name,
                      extraPrice: o.extraPrice,
                      extraCost: o.extraCost,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList();
      _addOns = p.addOns
          .map((a) => AddOn(id: a.id, name: a.name, price: a.price, costPrice: a.costPrice))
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

  // ── Load categories ───────────────────────────────────────────────────────

  Future<void> _loadCategories() async {
    try {
      final data = await CategoryService.fetchAll();
      if (mounted) setState(() => _categories = data);
    } catch (_) {
      // Gagal load — chip tidak muncul, tidak masalah
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  // ── Pick image ────────────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      maxHeight: 1080,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    final ext = file.path.split('.').last.toLowerCase();
    setState(() {
      _imageBytes = bytes;
      _imageExt = ext == 'png' ? 'png' : 'jpg';
      _imagePath = file.path; // lokal, hanya untuk preview
    });
  }

  // ── Bottom sheets ─────────────────────────────────────────────────────────

  Future<T?> _showSheet<T>(Widget child) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => child,
    );
  }

  Future<void> _openVariantSheet({int? index}) async {
    final result = await _showSheet<VariantGroup>(
      _VariantSheet(
        initial: index == null ? null : _variantGroups[index],
        onDelete: index == null ? null : () => setState(() => _variantGroups.removeAt(index)),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _variantGroups.add(result);
      } else {
        _variantGroups[index] = result;
      }
    });
  }

  Future<void> _openAddOnSheet({int? index}) async {
    final result = await _showSheet<AddOn>(
      _AddOnSheet(
        initial: index == null ? null : _addOns[index],
        onDelete: index == null ? null : () => setState(() => _addOns.removeAt(index)),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _addOns.add(result);
      } else {
        _addOns[index] = result;
      }
    });
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final price = double.tryParse(_priceCtrl.text.replaceAll('.', '').trim()) ?? 0;

    if (name.isEmpty || desc.isEmpty || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama, deskripsi, dan harga wajib diisi'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      // 1. Build product object
      final product = Product(
        id: widget.product?.id ?? _newId(),
        name: name,
        description: desc,
        price: price,
        costPrice: double.tryParse(_costPriceCtrl.text.replaceAll('.', '').trim()) ?? 0,
        imageUrl: _imagePath,
        categoryId: _categoryId,
        variantGroups: _variantGroups,
        addOns: _addOns,
      );

      // 2. Save to Supabase
      Product saved;
      if (_isEdit) {
        saved = await ProductService.update(product);
      } else {
        saved = await ProductService.create(product);
      }

      // 3. Upload image jika ada yang baru dipilih
      if (_imageBytes != null && _imageExt != null) {
        final imageUrl = await ProductService.uploadImage(_imageBytes!, saved.id, _imageExt!);
        // Update image_url setelah upload
        saved = await ProductService.update(
          Product(
            id: saved.id,
            name: saved.name,
            description: saved.description,
            price: saved.price,
            costPrice: saved.costPrice,
            imageUrl: imageUrl,
            categoryId: saved.categoryId,
            variantGroups: saved.variantGroups,
            addOns: saved.addOns,
          ),
        );
      }

      if (!mounted) return;
      widget.onSaved?.call(saved);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan: ${e.toString()}'),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: const Text(
          'Hapus Produk',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Yakin ingin menghapus "${_nameCtrl.text.trim()}"?',
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal', style: TextStyle(color: AppColors.subtle)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                await ProductService.softDelete(widget.product!.id);
                if (!mounted) return;
                widget.onDeleted?.call(widget.product!.id);
                Navigator.pop(context);
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Gagal menghapus produk'),
                      backgroundColor: Color(0xFFB91C1C),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text(
              'Hapus',
              style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
            ),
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
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.primary, size: 20),
        ),
        title: Text(
          _isEdit ? 'Edit Produk' : 'Tambah Produk',
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Image ────────────────────────────────────────
                  _ImageArea(imagePath: _imagePath, imageBytes: _imageBytes, onTap: _pickImage),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Informasi Produk ─────────────────────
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
                          label: 'Harga Jual',
                          hint: '0',
                          controller: _priceCtrl,
                          prefixText: 'Rp ',
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          label: 'Harga Modal (HPP)',
                          hint: '0',
                          controller: _costPriceCtrl,
                          prefixText: 'Rp ',
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          textInputAction: TextInputAction.done,
                        ),

                        const SizedBox(height: 28),

                        // ── Kategori ─────────────────────────────
                        _sectionLabel('Kategori'),
                        const SizedBox(height: 12),
                        if (_loadingCategories)
                          const SizedBox(
                            height: 36,
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          )
                        else if (_categories.isEmpty)
                          const Text(
                            'Belum ada kategori',
                            style: TextStyle(fontSize: 13, color: AppColors.subtle),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _categories.map((c) {
                              final active = _categoryId == c.id;
                              return _Chip(
                                label: c.name,
                                selected: active,
                                onTap: () => setState(() => _categoryId = active ? null : c.id),
                              );
                            }).toList(),
                          ),

                        const SizedBox(height: 28),

                        // ── Varian ───────────────────────────────
                        _sectionHeader('Varian', onAdd: () => _openVariantSheet()),
                        const SizedBox(height: 12),
                        if (_variantGroups.isEmpty)
                          const _EmptyHint('Belum ada varian')
                        else
                          ..._variantGroups.asMap().entries.map(
                            (e) => _SummaryTile(
                              key: ValueKey(e.value.id),
                              title: e.value.name,
                              badge: e.value.required ? 'Wajib' : null,
                              subtitle: e.value.options
                                  .map(
                                    (o) => o.extraPrice > 0
                                        ? '${o.name} (+Rp ${_rp(o.extraPrice)})'
                                        : o.name,
                                  )
                                  .join(', '),
                              onTap: () => _openVariantSheet(index: e.key),
                            ),
                          ),

                        const SizedBox(height: 28),

                        // ── Add-on ───────────────────────────────
                        _sectionHeader('Add-on', onAdd: () => _openAddOnSheet()),
                        const SizedBox(height: 12),
                        if (_addOns.isEmpty)
                          const _EmptyHint('Belum ada add-on')
                        else
                          ..._addOns.asMap().entries.map(
                            (e) => _SummaryTile(
                              key: ValueKey(e.value.id),
                              title: e.value.name,
                              subtitle:
                                  'Jual Rp ${_rp(e.value.price)}'
                                  '${e.value.costPrice > 0 ? '  •  Modal Rp ${_rp(e.value.costPrice)}' : ''}',
                              onTap: () => _openAddOnSheet(index: e.key),
                            ),
                          ),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom buttons ─────────────────────────────────────
          Container(
            color: AppColors.background,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              children: [
                AppButton(
                  label: _isEdit ? 'Simpan Perubahan' : 'Tambah Produk',
                  isLoading: _saving,
                  onPressed: _saving ? null : _save,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Hapus Produk',
                    prefixIcon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    onPressed: _saving ? null : _confirmDelete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary),
  );

  Widget _sectionHeader(String text, {required VoidCallback onAdd}) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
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

// ─── Helpers ──────────────────────────────────────────────────────────────────

/// 15000 -> "15.000"
String _rp(double v) {
  final s = v.toStringAsFixed(0);
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}

double _parseNum(String s) => double.tryParse(s.replaceAll('.', '').trim()) ?? 0;

// ─── Image Area ───────────────────────────────────────────────────────────────

class _ImageArea extends StatelessWidget {
  final String? imagePath;
  final Uint8List? imageBytes;
  final VoidCallback onTap;

  const _ImageArea({this.imagePath, this.imageBytes, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = imageBytes != null || (imagePath != null && imagePath!.isNotEmpty);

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
    Widget img;
    if (imageBytes != null) {
      img = Image.memory(imageBytes!, fit: BoxFit.cover, width: double.infinity);
    } else {
      img = Image.network(
        imagePath!,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        img,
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
                Text(
                  'Ganti',
                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                ),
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
          child: const Icon(Icons.add_photo_alternate_outlined, color: AppColors.subtle, size: 24),
        ),
        const SizedBox(height: 10),
        const Text(
          'Tambah Foto Produk',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.subtle),
        ),
        const SizedBox(height: 4),
        const Text('Pilih dari galeri', style: TextStyle(fontSize: 12, color: AppColors.border)),
      ],
    );
  }
}

// ─── Chip ─────────────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? Colors.white : AppColors.onBackground,
          ),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: const TextStyle(fontSize: 13, color: AppColors.border)),
  );
}

// ─── Summary Tile (varian & add-on di form utama) ─────────────────────────────

class _SummaryTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? badge;
  final VoidCallback onTap;

  const _SummaryTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: AppColors.subtle, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─── Sheet scaffold (dipakai bareng oleh sheet varian & add-on) ───────────────

class _SheetFrame extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget footer;

  const _SheetFrame({required this.title, required this.body, required this.footer});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppColors.subtle),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: body,
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: footer),
          ),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  final String? text;
  const _ErrorText(this.text);
  @override
  Widget build(BuildContext context) {
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(text!, style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C))),
    );
  }
}

// ─── Variant Sheet ────────────────────────────────────────────────────────────

class _OptionDraft {
  final String? id;
  final TextEditingController name;
  final TextEditingController extraPrice;
  final TextEditingController extraCost;

  _OptionDraft({this.id, String name = '', double price = 0, double cost = 0})
    : name = TextEditingController(text: name),
      extraPrice = TextEditingController(text: price > 0 ? price.toStringAsFixed(0) : ''),
      extraCost = TextEditingController(text: cost > 0 ? cost.toStringAsFixed(0) : '');

  void dispose() {
    name.dispose();
    extraPrice.dispose();
    extraCost.dispose();
  }
}

class _VariantSheet extends StatefulWidget {
  final VariantGroup? initial;
  final VoidCallback? onDelete;

  const _VariantSheet({this.initial, this.onDelete});

  @override
  State<_VariantSheet> createState() => _VariantSheetState();
}

class _VariantSheetState extends State<_VariantSheet> {
  final _nameCtrl = TextEditingController();
  final List<_OptionDraft> _options = [];
  bool _required = false;
  String? _error;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final g = widget.initial;
    if (g != null) {
      _nameCtrl.text = g.name;
      _required = g.required;
      for (final o in g.options) {
        _options.add(_OptionDraft(id: o.id, name: o.name, price: o.extraPrice, cost: o.extraCost));
      }
    }
    if (_options.isEmpty) _options.add(_OptionDraft());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final valid = _options.where((o) => o.name.text.trim().isNotEmpty).toList();

    if (name.isEmpty) {
      setState(() => _error = 'Nama varian wajib diisi');
      return;
    }
    if (valid.isEmpty) {
      setState(() => _error = 'Minimal isi satu pilihan');
      return;
    }

    final stamp = DateTime.now().microsecondsSinceEpoch;
    Navigator.pop(
      context,
      VariantGroup(
        id: widget.initial?.id ?? stamp.toString(),
        name: name,
        required: _required,
        options: [
          for (var i = 0; i < valid.length; i++)
            VariantOption(
              id: valid[i].id ?? '$stamp$i',
              name: valid[i].name.text.trim(),
              extraPrice: _parseNum(valid[i].extraPrice.text),
              extraCost: _parseNum(valid[i].extraCost.text),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: _isEdit ? 'Edit Varian' : 'Tambah Varian',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Nama Varian',
            hint: 'cth. Ukuran, Level Pedas',
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),

          // Toggle wajib
          GestureDetector(
            onTap: () => setState(() => _required = !_required),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Wajib dipilih pelanggan',
                    style: TextStyle(fontSize: 14, color: AppColors.onBackground),
                  ),
                ),
                Switch(
                  value: _required,
                  activeColor: AppColors.primary,
                  onChanged: (v) => setState(() => _required = v),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          const Text(
            'Pilihan',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
          const SizedBox(height: 10),

          ..._options.asMap().entries.map((e) {
            final i = e.key;
            final o = e.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Pilihan ${i + 1}',
                          hint: 'cth. Medium',
                          controller: o.name,
                          textInputAction: TextInputAction.next,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: AppIconButton(
                          icon: Icons.close,
                          variant: AppButtonVariant.ghost,
                          size: AppButtonSize.xs,
                          onPressed: () => setState(() {
                            _options.removeAt(i).dispose();
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppTextField(
                    label: 'Harga Jual Tambah',
                    hint: '0',
                    prefixText: '+Rp ',
                    controller: o.extraPrice,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  AppTextField(
                    label: 'Harga Modal Tambah',
                    hint: '0',
                    prefixText: '+Rp ',
                    controller: o.extraCost,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.done,
                  ),
                ],
              ),
            );
          }),

          GestureDetector(
            onTap: () => setState(() => _options.add(_OptionDraft())),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.add_rounded, size: 18, color: AppColors.subtle),
                  SizedBox(width: 6),
                  Text('Tambah pilihan', style: TextStyle(fontSize: 13, color: AppColors.subtle)),
                ],
              ),
            ),
          ),
        ],
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ErrorText(_error),
          AppButton(label: _isEdit ? 'Simpan Varian' : 'Tambah Varian', onPressed: _submit),
          if (_isEdit && widget.onDelete != null) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Hapus Varian',
              prefixIcon: Icons.delete_outline_rounded,
              variant: AppButtonVariant.danger,
              onPressed: () {
                Navigator.pop(context);
                widget.onDelete!.call();
              },
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Add-on Sheet ─────────────────────────────────────────────────────────────

class _AddOnSheet extends StatefulWidget {
  final AddOn? initial;
  final VoidCallback? onDelete;

  const _AddOnSheet({this.initial, this.onDelete});

  @override
  State<_AddOnSheet> createState() => _AddOnSheetState();
}

class _AddOnSheetState extends State<_AddOnSheet> {
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  String? _error;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final a = widget.initial;
    if (a != null) {
      _nameCtrl.text = a.name;
      _priceCtrl.text = a.price > 0 ? a.price.toStringAsFixed(0) : '';
      _costCtrl.text = a.costPrice > 0 ? a.costPrice.toStringAsFixed(0) : '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama add-on wajib diisi');
      return;
    }
    Navigator.pop(
      context,
      AddOn(
        id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        price: _parseNum(_priceCtrl.text),
        costPrice: _parseNum(_costCtrl.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: _isEdit ? 'Edit Add-on' : 'Tambah Add-on',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Nama Add-on',
            hint: 'cth. Extra Keju',
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Harga Jual',
            hint: '0',
            prefixText: 'Rp ',
            controller: _priceCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Harga Modal',
            hint: '0',
            prefixText: 'Rp ',
            controller: _costCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
          ),
        ],
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ErrorText(_error),
          AppButton(label: _isEdit ? 'Simpan Add-on' : 'Tambah Add-on', onPressed: _submit),
          if (_isEdit && widget.onDelete != null) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Hapus Add-on',
              prefixIcon: Icons.delete_outline_rounded,
              variant: AppButtonVariant.danger,
              onPressed: () {
                Navigator.pop(context);
                widget.onDelete!.call();
              },
            ),
          ],
        ],
      ),
    );
  }
}
