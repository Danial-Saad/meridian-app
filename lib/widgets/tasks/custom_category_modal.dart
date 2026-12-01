import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../models/domain.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../shared/field_label.dart';
import '../shared/mrd_bidi_text_field.dart';

Future<CustomCategory?> showCustomCategoryModal(
  BuildContext context, {
  CustomCategory? category,
}) async {
  return showModalBottomSheet<CustomCategory>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _CustomCategoryModalSheet(category: category),
  );
}

class _CustomCategoryModalSheet extends StatefulWidget {
  final CustomCategory? category;
  const _CustomCategoryModalSheet({this.category});

  @override
  State<_CustomCategoryModalSheet> createState() =>
      _CustomCategoryModalSheetState();
}

class _CustomCategoryModalSheetState extends State<_CustomCategoryModalSheet> {
  late final TextEditingController _nameCtrl;
  final FocusNode _nameFocus = FocusNode();
  late String _emoji;
  late Color _color;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _emoji = c?.emoji ?? kCategoryEmojis.first;
    _color = c != null ? hexToColor(c.colorHex) : kCategoryColors.first;
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() {
        _error = isAr ? 'يرجى إدخال اسم الفئة' : 'Please enter a category name';
      });
      return;
    }

    final store = context.read<MeridianStore>();
    final colorHex = colorToHex(_color);

    if (widget.category != null) {
      final updated = widget.category!.copyWith(
        name: name,
        colorHex: colorHex,
        emoji: _emoji,
      );
      final list = store.settings.customCategories.map((c) {
        return c.id == updated.id ? updated : c;
      }).toList();
      store.updateSettings((s) => s.copyWith(customCategories: list));
      Navigator.of(context).pop(updated);
    } else {
      final newCat = CustomCategory(
        id: uid(),
        name: name,
        colorHex: colorHex,
        emoji: _emoji,
      );
      store.addCustomCategory(newCat);
      Navigator.of(context).pop(newCat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isEdit = widget.category != null;

    final title = isEdit
        ? (isAr ? 'تعديل الفئة' : 'Edit Category')
        : (isAr ? 'إضافة فئة جديدة' : 'New Category');
    final nameLabel = isAr ? 'اسم الفئة' : 'Category Name';
    final nameHint = isAr ? 'مثال: جامعة، تسوق، تصميم...' : 'e.g. University, Shopping...';
    final iconLabel = isAr ? 'الأيقونة' : 'Icon';
    final colorLabel = isAr ? 'اللون' : 'Color';
    final saveLabel = isAr ? 'حفظ الفئة' : 'Save Category';

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.bgElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: c.border),
        ),
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: c.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FieldLabel(nameLabel, c: c),
              MrdBidiTextField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                style: TextStyle(color: c.text, fontSize: 14),
                decoration: mrdInputDecoration(c, hint: nameHint),
                onChanged: (_) => setState(() => _error = null),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!, style: TextStyle(color: c.dangerText, fontSize: 12)),
              ],
              const SizedBox(height: 16),
              FieldLabel(iconLabel, c: c),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kCategoryEmojis.map((e) {
                  final selected = e == _emoji;
                  return InkWell(
                    onTap: () => setState(() => _emoji = e),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: selected ? c.primaryBg : c.surface,
                        border: Border.all(
                          color: selected ? c.primary : c.border,
                          width: selected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Text(e, style: const TextStyle(fontSize: 18)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              FieldLabel(colorLabel, c: c),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kCategoryColors.map((col) {
                  final selected = col == _color;
                  return InkWell(
                    onTap: () => setState(() => _color = col),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: col,
                        border: selected
                            ? Border.all(color: c.text, width: 2.5)
                            : null,
                      ),
                      child: selected
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  saveLabel,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
