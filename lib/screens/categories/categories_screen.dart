import 'package:flutter/material.dart';
import '../../models/category.dart';
import '../../providers/session_provider.dart';
import '../../services/category_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/app_text_field.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<Category> _categories = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ── Data ──────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await CategoryService.fetchAll();
      if (mounted) setState(() => _categories = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── RBAC helper ───────────────────────────────────────────────────────────

  bool get _isAdmin =>
      SessionScope.of(context).user?.can('manage_categories') ?? false;

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (!_isAdmin) return;
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = _categories.removeAt(oldIndex);
      _categories.insert(newIndex, item);
      for (var i = 0; i < _categories.length; i++) {
        _categories[i].order = i;
      }
    });
    try {
      await CategoryService.reorder(_categories);
    } catch (_) {
      _showError('Gagal menyimpan urutan');
      _load(); // revert on error
    }
  }

  void _showFormSheet({Category? existing}) {
    if (!_isAdmin) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryFormSheet(
        existing: existing,
        onSave: (name) async {
          try {
            if (existing != null) {
              await CategoryService.updateName(existing.id, name);
              setState(() => existing.name = name);
            } else {
              final newCat = await CategoryService.create(
                  name, _categories.length);
              setState(() => _categories.add(newCat));
            }
          } catch (_) {
            if (mounted) _showError('Gagal menyimpan kategori');
          }
        },
      ),
    );
  }

  void _confirmDelete(Category cat) {
    if (!_isAdmin) return;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: const Text('Hapus Kategori',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: Text(
          'Kategori "${cat.name}" akan dihapus.\nData ini masih bisa dipulihkan.',
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal',
                style: TextStyle(color: AppColors.subtle)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx); // pakai dialogCtx bukan context
              try {
                await CategoryService.softDelete(cat.id);
                if (!mounted) return;
                setState(() {
                  _categories.removeWhere((c) => c.id == cat.id);
                  for (var i = 0; i < _categories.length; i++) {
                    _categories[i].order = i;
                  }
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('"${cat.name}" dihapus'),
                    behavior: SnackBarBehavior.floating,
                    action: SnackBarAction(
                      label: 'Pulihkan',
                      onPressed: () async {
                        try {
                          await CategoryService.restore(cat.id);
                          _load();
                        } catch (_) {
                          if (mounted) _showError('Gagal memulihkan');
                        }
                      },
                    ),
                  ),
                );
              } catch (_) {
                if (mounted) _showError('Gagal menghapus kategori');
              }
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

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFFB91C1C),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isAdmin = _isAdmin;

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
        title: const Text(
          'Kelola Kategori',
          style: TextStyle(
              color: AppColors.primary,
              fontSize: 17,
              fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
      ),
      body: _loading
          ? Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SkeletonList(
                label: 'Memuat kategori',
                tile: SkeletonTile(
                  leadingSize: 24,
                  trailing: isAdmin
                      ? const Row(
                          spacing: 8,
                          children: [
                            SkeletonBlock(width: 32, height: 32, radius: 10),
                            SkeletonBlock(width: 32, height: 32, radius: 10),
                          ],
                        )
                      : null,
                  child: const SkeletonLine(0.55, height: 14),
                ),
              ),
            )
          : _error != null
              ? _buildError()
              : Stack(
                  children: [
                    _categories.isEmpty ? _buildEmpty() : _buildList(isAdmin),

                    // FAB tambah — hanya admin
                    if (isAdmin)
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 24,
                        child: AppButton(
                          label: 'Tambah Kategori',
                          prefixIcon: Icons.add_rounded,
                          onPressed: () => _showFormSheet(),
                        ),
                      ),
                  ],
                ),
    );
  }

  Widget _buildList(bool isAdmin) {
    // Cashier tidak bisa drag — gunakan ListView biasa
    if (!isAdmin) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        itemCount: _categories.length,
        itemBuilder: (_, i) => _CategoryTile(
          key: ValueKey(_categories[i].id),
          category: _categories[i],
          index: i,
          isAdmin: false,
          onEdit: () {},
          onDelete: () {},
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      itemCount: _categories.length,
      proxyDecorator: (child, _, __) => Material(
        color: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
      onReorder: _reorder,
      itemBuilder: (_, i) {
        final cat = _categories[i];
        return _CategoryTile(
          key: ValueKey(cat.id),
          category: cat,
          index: i,
          isAdmin: true,
          onEdit: () => _showFormSheet(existing: cat),
          onDelete: () => _confirmDelete(cat),
        );
      },
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.category_outlined,
              size: 72, color: AppColors.border),
          const SizedBox(height: 16),
          const Text('Belum ada kategori',
              style: TextStyle(
                  fontSize: 17,
                  color: AppColors.subtle,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: AppColors.border),
          const SizedBox(height: 12),
          const Text('Gagal memuat kategori',
              style:
                  TextStyle(fontSize: 15, color: AppColors.subtle)),
          const SizedBox(height: 20),
          AppButton(
            label: 'Coba Lagi',
            size: AppButtonSize.md,
            isFullWidth: false,
            onPressed: _load,
          ),
        ],
      ),
    );
  }
}

// ─── Tile ─────────────────────────────────────────────────────────────────────

class _CategoryTile extends StatelessWidget {
  final Category category;
  final int index;
  final bool isAdmin;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryTile({
    super.key,
    required this.category,
    required this.index,
    required this.isAdmin,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          // Drag handle — hanya tampil untuk admin
          if (isAdmin)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Icon(Icons.drag_handle_rounded,
                    size: 20, color: AppColors.border),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.drag_handle_rounded,
                  size: 20, color: Colors.transparent),
            ),

          const SizedBox(width: 14),

          Expanded(
            child: Text(
              category.name,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),

          // Action buttons — hanya tampil untuk admin
          if (isAdmin) ...[
            AppIconButton(
              icon: Icons.edit_outlined,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.xs,
              onPressed: onEdit,
            ),
            const SizedBox(width: 8),
            AppIconButton(
              icon: Icons.delete_outline_rounded,
              variant: AppButtonVariant.danger,
              size: AppButtonSize.xs,
              onPressed: onDelete,
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Form Sheet ───────────────────────────────────────────────────────────────

class _CategoryFormSheet extends StatefulWidget {
  final Category? existing;
  final void Function(String name) onSave;

  const _CategoryFormSheet({this.existing, required this.onSave});

  @override
  State<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<_CategoryFormSheet> {
  late final TextEditingController _nameCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      widget.onSave(name);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isEdit ? 'Edit Kategori' : 'Tambah Kategori',
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          AppTextField(
            label: 'Nama Kategori',
            hint: 'cth. Makanan, Minuman…',
            controller: _nameCtrl,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Batal',
                  variant: AppButtonVariant.outline,
                  size: AppButtonSize.md,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  label: isEdit ? 'Simpan' : 'Tambah',
                  size: AppButtonSize.md,
                  isLoading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
