import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget buildWebInputDisplayField(String label, String? value, {IconData? icon}) {
  final displayVal = (value != null && value.trim().isNotEmpty && value != '----') ? value.trim() : '';
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: WebPalette.neutral700,
        ),
      ),
      const SizedBox(height: 6),
      Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: WebPalette.neutral50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: WebPalette.neutral400),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                displayVal,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: WebPalette.neutral900,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget buildWebDataRow(
  BuildContext context,
  String label,
  String value, {
  bool canCopy = false,
  Widget? trailing,
}) {
  final largeScale = textScaleOf(context) >= 1.35;
  final valueRow = Row(
    children: [
      Expanded(
        child: Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: value == '----' ? FontWeight.normal : FontWeight.w600,
            color: value == '----' ? WebPalette.neutral400 : WebPalette.neutral900,
          ),
        ),
      ),
      if (canCopy)
        InkWell(
          onTap: () {
            Clipboard.setData(ClipboardData(text: value));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('profile.common.copied'.tr(args: {'label': label})),
                        duration: const Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(LucideIcons.copy, size: 13, color: WebPalette.neutral400),
                  ),
                ),
              ?trailing,
            ],
          );

  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: largeScale
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              const SizedBox(height: 2),
              valueRow,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              ),
              Expanded(child: valueRow),
            ],
          ),
  );
}

Widget buildProfileInputField({
  required String label,
  required TextEditingController controller,
  required String hintText,
  IconData? prefixIcon,
  TextInputType keyboardType = TextInputType.text,
  bool isRequired = false,
  String? errorText,
  ValueChanged<String>? onChanged,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
          if (isRequired)
            const Text(' *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.danger500)),
        ],
      ),
      const SizedBox(height: 5),
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
        decoration: InputDecoration(
          hintText: hintText,
          errorText: errorText,
          hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
          prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 16, color: WebPalette.neutral400) : null,
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          filled: true,
          fillColor: WebPalette.neutral50,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.info500X4f46e5)),
        ),
      ),
    ],
  );
}

// Maps a stored (Vietnamese) relationship value to its localized display label.
String profileRelationLabel(String value) {
  const keys = {
    'Vợ / Chồng': 'profile.relation.spouse',
    'Bố': 'profile.relation.father',
    'Mẹ': 'profile.relation.mother',
    'Con': 'profile.relation.child',
    'Anh / Chị / Em': 'profile.relation.sibling',
    'Bạn bè': 'profile.relation.friend',
    'Khác': 'profile.relation.other',
  };
  final key = keys[value];
  return key != null ? key.tr() : value;
}

Widget buildProfileRelationshipDropdown({
  required TextEditingController relationController,
  required ValueChanged<String> onChanged,
}) {
  const relations = ['Vợ / Chồng', 'Bố', 'Mẹ', 'Con', 'Anh / Chị / Em', 'Bạn bè', 'Khác'];
  final currentVal = relationController.text.trim();
  final itemsList = [...relations];
  if (currentVal.isNotEmpty && !itemsList.contains(currentVal)) {
    itemsList.insert(0, currentVal);
  }
  final effectiveVal = currentVal.isNotEmpty ? currentVal : null;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text('profile.common.relationship'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
          const Text(' *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.danger500)),
        ],
      ),
      const SizedBox(height: 5),
      DropdownButtonFormField<String>(
        initialValue: effectiveVal,
        isExpanded: true,
        decoration: InputDecoration(
          hintText: 'profile.common.relationship_hint'.tr(),
          hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
          prefixIcon: const Icon(LucideIcons.users, size: 16, color: WebPalette.neutral400),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          filled: true,
          fillColor: WebPalette.neutral50,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.info500X4f46e5)),
        ),
        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
        icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
        items: itemsList.map((rel) {
          return DropdownMenuItem<String>(
            value: rel,
            child: Text(profileRelationLabel(rel), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900)),
          );
        }).toList(),
        onChanged: (val) {
          if (val != null) {
            onChanged(val);
          }
        },
      ),
    ],
  );
}

Widget buildWebDocumentCard({
  required String title,
  required String docKey,
  required dynamic uploadedDoc,
  bool isRequired = false,
  required VoidCallback onPickDocument,
}) {
  final hasFile = uploadedDoc != null;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              title,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isRequired) ...[
            const SizedBox(width: 3),
            Text('profile.common.required'.tr(), style: const TextStyle(fontSize: 9.5, color: WebPalette.danger500, fontWeight: FontWeight.w600)),
          ],
        ],
      ),
      const SizedBox(height: 6),

      Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: hasFile ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hasFile ? WebPalette.info300X93c5fd : WebPalette.neutral200),
        ),
        child: Center(
          child: hasFile
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(LucideIcons.circleCheck, size: 18, color: WebPalette.info500),
                    const SizedBox(height: 4),
                    Text(
                      ((uploadedDoc is Map) ? uploadedDoc['name'] : null)?.toString() ?? 'profile.common.uploaded'.tr(),
                      style: const TextStyle(fontSize: 10, color: WebPalette.info700X1e40af, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                )
              : Text('profile.common.not_available'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral400)),
        ),
      ),
      const SizedBox(height: 6),

      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 30),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onPickDocument,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              side: const BorderSide(color: WebPalette.neutral300),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              backgroundColor: Colors.white,
            ),
            child: Text(
              hasFile ? 'profile.common.replace_file'.tr() : 'common.upload'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
            ),
          ),
        ),
      ),
    ],
  );
}
