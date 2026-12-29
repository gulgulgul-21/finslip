import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/category_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'icon_picker_helper.dart';

/// Shows a clean Minimal modal bottom sheet to create or edit a custom category.
/// Returns the saved [CategoryModel] if saved, or null if canceled.
Future<CategoryModel?> showCategoryEditorSheet(
  BuildContext context, {
  CategoryModel? existing,
  CategoryKind initialKind = CategoryKind.expense,
}) {
  return showModalBottomSheet<CategoryModel>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _CategoryEditorSheet(
      existing: existing,
      initialKind: initialKind,
    ),
  );
}

class _CategoryEditorSheet extends StatefulWidget {
  final CategoryModel? existing;
  final CategoryKind initialKind;

  const _CategoryEditorSheet({
    this.existing,
    required this.initialKind,
  });

  @override
  State<_CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<_CategoryEditorSheet> {
  static const List<int> _palette = [
    0xFF18181B, // Matte Charcoal
    0xFF2563EB, // Cobalt Blue
    0xFF16A34A, // Sage Green
    0xFFDC2626, // Crimson Red
    0xFFEA580C, // Warm Orange
    0xFFD97706, // Amber
    0xFF0D9488, // Teal
    0xFF4F46E5, // Indigo
    0xFF9333EA, // Purple
    0xFFDB2777, // Rose
    0xFF64748B, // Slate
    0xFF0284C7, // Sky
  ];

  late final TextEditingController _nameCtrl;
  late CategoryKind _kind;
  late String _iconKey;
  late int _colorValue;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.nameTh ?? '');
    _kind = ex?.kind ?? widget.initialKind;
    _iconKey = ex?.iconKey ??
        (_kind == CategoryKind.income
            ? 'salary'
            : (_kind == CategoryKind.invest ? 'us_stock' : 'other_expense'));
    _colorValue = ex?.colorValue ?? _palette.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final provider = context.read<AppProvider>();
    final category = CategoryModel(
      id: widget.existing?.id ?? 'cat_custom_${const Uuid().v4()}',
      nameTh: name,
      nameEn: name,
      kind: _kind,
      iconKey: _iconKey,
      colorValue: _colorValue,
      isDefault: widget.existing?.isDefault ?? false,
      sortOrder: widget.existing?.sortOrder ?? provider.categories.length,
    );

    await provider.saveCategory(category);
    if (mounted) {
      Navigator.pop(context, category);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleSurface =
        isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        6,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.existing == null
                  ? s.t('เพิ่มหมวดหมู่ใหม่', 'New Category')
                  : s.t('แก้ไขหมวดหมู่', 'Edit Category'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            SegmentedButton<CategoryKind>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: CategoryKind.expense,
                  label: Text(s.t('รายจ่าย', 'Expense')),
                ),
                ButtonSegment(
                  value: CategoryKind.income,
                  label: Text(s.t('รายรับ', 'Income')),
                ),
                ButtonSegment(
                  value: CategoryKind.invest,
                  label: Text(s.t('ลงทุน/ออม', 'Invest')),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (set) => setState(() => _kind = set.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              autofocus: widget.existing == null,
              decoration: InputDecoration(
                labelText: s.t(
                  'ชื่อหมวดหมู่ (เช่น สัตว์เลี้ยง, กาแฟ, ค่าเช่ารับ)',
                  'Category Name',
                ),
                prefixIcon: Icon(
                  AppIcons.fromKey(_iconKey),
                  color: Color(_colorValue),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              s.t('เลือกสี', 'Color'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _palette.map((c) {
                final selected = c == _colorValue;
                return GestureDetector(
                  onTap: () => setState(() => _colorValue = c),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(
                              color: Theme.of(context).colorScheme.onSurface,
                              width: 2.5,
                            )
                          : null,
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded,
                            size: 16, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              s.t('เลือกไอคอน', 'Icon'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 160,
              child: GridView.builder(
                itemCount: AppIcons.categoryKeys.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemBuilder: (_, i) {
                  final key = AppIcons.categoryKeys[i];
                  final selected = key == _iconKey;
                  return InkWell(
                    onTap: () => setState(() => _iconKey = key),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: selected
                            ? Color(_colorValue).withValues(alpha: 0.16)
                            : subtleSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? Color(_colorValue) : borderColor,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Icon(
                        AppIcons.fromKey(key),
                        size: 20,
                        color: selected
                            ? Color(_colorValue)
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(s.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _save,
                    child: Text(s.save),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
