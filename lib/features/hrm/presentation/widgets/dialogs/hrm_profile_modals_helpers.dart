part of 'hrm_profile_modals.dart';

final HrmAttendanceService _service = HrmAttendanceService();

  // ==========================================
  // HELPER WIDGETS
  // ==========================================
Widget _buildFormInputField({
    required String label,
    required TextEditingController controller,
    String? hintText,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F172A)),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2563EB))),
          ),
        ),
      ],
    );
  }

Widget _buildSectionHeader(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: const Color(0xFF2563EB)),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A), letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }

Widget _buildSectionCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(children: children),
    );
  }

Widget _buildDataRow(String label, String value, {Color? valueColor, Widget? customValueWidget, bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: customValueWidget ??
                  Text(
                    value,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: valueColor ?? const Color(0xFF0F172A),
                      height: 1.35,
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }

Widget _buildDocUploadBox({
    required String title,
    required bool isRequired,
    String? uploadedFileName,
    required VoidCallback onTap,
  }) {
    final bool isUploaded = uploadedFileName != null && uploadedFileName.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: isUploaded ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isUploaded ? const Color(0xFFA7F3D0) : const Color(0xFFCBD5E1), style: BorderStyle.solid),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isUploaded ? const Color(0xFF065F46) : const Color(0xFF334155)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          if (isRequired)
            Text('hrm_modals.profile.bat_buoc'.tr(), style: TextStyle(fontSize: 8.5, color: Color(0xFFDC2626), fontWeight: FontWeight.bold))
          else
            Text('hrm_modals.profile.tuy_chon'.tr(), style: TextStyle(fontSize: 8.5, color: Color(0xFF94A3B8))),
          const SizedBox(height: 8),
          Text(
            isUploaded ? 'hrm_modals.profile.da_co_file'.tr() : 'hrm_modals.profile.chua_co'.tr(),
            style: TextStyle(fontSize: 11, fontWeight: isUploaded ? FontWeight.bold : FontWeight.normal, color: isUploaded ? const Color(0xFF059669) : const Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: isUploaded ? const Color(0xFF10B981) : const Color(0xFFCBD5E1)),
              ),
              child: Text(
                isUploaded ? 'hrm_modals.profile.doi_tep'.tr() : 'hrm_modals.profile.tai_len'.tr(),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isUploaded ? const Color(0xFF059669) : const Color(0xFF334155)),
              ),
            ),
          ),
        ],
      ),
    );
  }

Widget _buildInteractiveTableSection({
    required String title,
    String? subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    required List<String> columns,
    required List<List<String>> items,
    required String emptyMessage,
    required Function(int) onDelete,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                    ],
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: onAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: const Size(0, 28),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  elevation: 0,
                ),
                child: Text(actionLabel, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(columns.isNotEmpty ? columns[0] : '', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                ),
                Expanded(
                  flex: 3,
                  child: Text(columns.length > 1 ? columns[1] : '', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                ),
                if (columns.length > 3)
                  Expanded(
                    flex: 3,
                    child: Text(columns[2], style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                  ),
                SizedBox(
                  width: 36,
                  child: Text(columns.last, textAlign: TextAlign.right, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(emptyMessage, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
              ),
            )
          else
            ...items.asMap().entries.map((entry) {
              final idx = entry.key;
              final row = entry.value;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(row.isNotEmpty ? row[0] : '', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(row.length > 1 ? row[1] : '', style: const TextStyle(fontSize: 11, color: Color(0xFF475569))),
                    ),
                    if (columns.length > 3)
                      Expanded(
                        flex: 3,
                        child: Text(row.length > 2 ? row[2] : '', style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                      ),
                    SizedBox(
                      width: 36,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => onDelete(idx),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

Widget _buildStatusBadge(String status) {
    final s = status.toUpperCase();
    String label = 'hrm_modals.profile.chinh_thuc_2'.tr();
    Color bg = const Color(0xFFECFDF5);
    Color fg = const Color(0xFF059669);

    if (s == 'PROBATION' || s.contains('THỬ VIỆC')) {
      label = 'hrm_modals.profile.thu_viec_2'.tr();
      bg = const Color(0xFFFFFBEB);
      fg = const Color(0xFFD97706);
    } else if (s == 'SUSPENDED' || s == 'ON_LEAVE' || s == 'LEAVE' || s.contains('TẠM NGHỈ')) {
      label = 'hrm_modals.profile.tam_nghi'.tr();
      bg = const Color(0xFFF5F3FF);
      fg = const Color(0xFF7C3AED);
    } else if (s == 'RESIGNED' || s == 'INACTIVE' || s.contains('ĐÃ NGHỈ')) {
      label = 'hrm_modals.profile.da_nghi_viec'.tr();
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF64748B);
    } else if (s == 'TERMINATED' || s.contains('CHẤM DỨT')) {
      label = 'hrm_modals.profile.cham_dut_hd'.tr();
      bg = const Color(0xFFFEF2F2);
      fg = const Color(0xFFDC2626);
    } else if (s.isNotEmpty && s != 'OFFICIAL' && s != 'ACTIVE') {
      label = status;
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF475569);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

String _formatDate(DateTime? dt) {
    if (dt == null) return '----';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }
