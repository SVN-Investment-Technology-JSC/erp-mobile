part of 'hrm_profile_modals.dart';

  // ==========================================
  // 4. MODAL: TẠO HỢP ĐỒNG NHÁP (1:1 VỚI REACT WEB)
  // ==========================================
void _showCreateContractModal(
    BuildContext context, {
    String? employeeId,
    String? defaultEmpName,
    String? defaultEmpCode,
    required Function(Map<String, dynamic>) onCreated,
  }) {
    String selectedType = 'DEFINITE';
    final codeCtrl = TextEditingController();
    final salaryCtrl = TextEditingController();
    final effectiveFromCtrl = TextEditingController(text: _formatDate(DateTime.now()));
    final effectiveToCtrl = TextEditingController();
    final signDateCtrl = TextEditingController(text: _formatDate(DateTime.now()));
    final fileUrlCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool isSubmitting = false;
    String? formError;

    final contractTypeOptions = {
      'DEFINITE': 'hrm_modals.profile.xac_dinh_thoi_han'.tr(),
      'INDEFINITE': 'hrm_modals.profile.khong_xac_dinh_thoi_han'.tr(),
      'PROBATION': 'hrm_modals.profile.thu_viec'.tr(),
      'AMENDMENT': 'hrm_modals.profile.phu_luc_gia_han'.tr(),
    };

    Future<void> pickDate(TextEditingController ctrl) async {
      DateTime initial = DateTime.now();
      if (ctrl.text.isNotEmpty) {
        try {
          final parts = ctrl.text.split('/');
          if (parts.length == 3) {
            initial = DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
          }
        } catch (_) {}
      }
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2000),
        lastDate: DateTime(2050),
      );
      if (picked != null) {
        ctrl.text = '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      }
    }

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(context).viewInsets.bottom + 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Modal Header (Matching Web Title & Close Button)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'hrm_modals.profile.tao_hop_dong_nhap'.tr(),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20, color: WebPalette.neutral500),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                if (defaultEmpName != null) ...[
                  Text('hrm_modals.profile.nhan_su_default_emp_name_default'.tr(args: {'default_emp_name': defaultEmpName, 'default_emp_code': defaultEmpCode}), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                  const SizedBox(height: 10),
                ] else
                  const SizedBox(height: 8),

                // Error Alert Banner
                if (formError != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: WebPalette.danger50Xfef2f2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.danger100Xfecaca),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.error_outline, color: WebPalette.danger500, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            formError!,
                            style: const TextStyle(fontSize: 12, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Field 1 & 2: Số hợp đồng / phụ lục * & Loại *
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: 'hrm_modals.profile.so_hop_dong_phu_luc'.tr(),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          const SizedBox(height: 5),
                          TextField(
                            controller: codeCtrl,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'hrm_modals.profile.nhap_so_hop_dong'.tr(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: 'hrm_modals.profile.loai_3'.tr(),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: WebPalette.neutral300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedType,
                                isExpanded: true,
                                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900, fontWeight: FontWeight.w500),
                                items: contractTypeOptions.entries
                                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setModalState(() => selectedType = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Field 3 & 4: Hiệu lực từ * & Hiệu lực đến
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: 'hrm_modals.profile.hieu_luc_tu_2'.tr(),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          const SizedBox(height: 5),
                          InkWell(
                            onTap: () async {
                              await pickDate(effectiveFromCtrl);
                              setModalState(() {});
                            },
                            child: IgnorePointer(
                              child: TextField(
                                controller: effectiveFromCtrl,
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'dd/mm/yyyy',
                                  suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: WebPalette.neutral500),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('hrm_modals.profile.hieu_luc_den'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                          const SizedBox(height: 5),
                          InkWell(
                            onTap: () async {
                              await pickDate(effectiveToCtrl);
                              setModalState(() {});
                            },
                            child: IgnorePointer(
                              child: TextField(
                                controller: effectiveToCtrl,
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'dd/mm/yyyy',
                                  suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: WebPalette.neutral500),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Field 5 & 6: Ngày ký & Mức lương thỏa thuận
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('hrm_modals.profile.ngay_ky'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                          const SizedBox(height: 5),
                          InkWell(
                            onTap: () async {
                              await pickDate(signDateCtrl);
                              setModalState(() {});
                            },
                            child: IgnorePointer(
                              child: TextField(
                                controller: signDateCtrl,
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'dd/mm/yyyy',
                                  suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: WebPalette.neutral500),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('hrm_modals.profile.muc_luong_thoa_thuan'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                          const SizedBox(height: 5),
                          TextField(
                            controller: salaryCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [MoneyInputFormatter()],
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'hrm_modals.profile.vi_du_15_000_000'.tr(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Field 7 & 8: Đường dẫn chứng từ & Ghi chú
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('hrm_modals.profile.duong_dan_chung_tu'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                          const SizedBox(height: 5),
                          TextField(
                            controller: fileUrlCtrl,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'hrm_modals.profile.url_duong_dan_chung_tu'.tr(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('common.note'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                          const SizedBox(height: 5),
                          TextField(
                            controller: noteCtrl,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'hrm_modals.profile.ghi_chu'.tr(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Action Buttons (Matching Web: Hủy & Xác nhận at Bottom Right)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        side: const BorderSide(color: WebPalette.neutral300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('common.cancel'.tr(), style: TextStyle(color: WebPalette.neutral600, fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final code = codeCtrl.text.trim();
                              if (code.isEmpty) {
                                setModalState(() => formError = 'hrm_modals.profile.vui_long_nhap_so_hop_dong'.tr());
                                return;
                              }
                              if (effectiveFromCtrl.text.trim().isEmpty) {
                                setModalState(() => formError = 'hrm_modals.profile.vui_long_chon_ngay_hieu_luc'.tr());
                                return;
                              }

                              setModalState(() {
                                isSubmitting = true;
                                formError = null;
                              });

                              String toIso(String ddmmyyyy) {
                                final p = ddmmyyyy.trim().split('/');
                                if (p.length == 3) {
                                  return '${p[2]}-${p[1].padLeft(2, '0')}-${p[0].padLeft(2, '0')}';
                                }
                                return ddmmyyyy;
                              }

                              final parsedSalary = salaryCtrl.text.replaceAll(',', '').replaceAll('.', '').trim();

                              String? cleanFileUrl = fileUrlCtrl.text.trim();
                              if (cleanFileUrl.isEmpty) {
                                cleanFileUrl = null;
                              } else if (!cleanFileUrl.startsWith('http://') && !cleanFileUrl.startsWith('https://') && !cleanFileUrl.startsWith('/')) {
                                cleanFileUrl = 'https://$cleanFileUrl';
                              }

                              final contractPayload = {
                                'contractCode': code,
                                'contractType': selectedType,
                                'effectiveFrom': toIso(effectiveFromCtrl.text),
                                if (effectiveToCtrl.text.trim().isNotEmpty) 'effectiveTo': toIso(effectiveToCtrl.text),
                                if (signDateCtrl.text.trim().isNotEmpty) 'signDate': toIso(signDateCtrl.text),
                                if (parsedSalary.isNotEmpty) 'baseSalary': num.tryParse(parsedSalary),
                                'fileUrl': ?cleanFileUrl,
                                if (noteCtrl.text.trim().isNotEmpty) 'note': noteCtrl.text.trim(),
                              };

                              if (employeeId == null || employeeId.isEmpty) {
                                setModalState(() {
                                  isSubmitting = false;
                                  formError = 'hrm_modals.profile.khong_xac_dinh_duoc_ma_nhan'.tr();
                                });
                                return;
                              }

                              final result = await _service.createEmployeeDraftContract(employeeId, contractPayload);

                              if (result['success'] != true) {
                                setModalState(() {
                                  isSubmitting = false;
                                  formError = result['message']?.toString() ?? 'hrm_modals.profile.tao_hop_dong_that_bai'.tr();
                                });
                                return;
                              }

                              if (context.mounted) {
                                Navigator.pop(ctx);
                                final createdData = result['data'] is Map<String, dynamic>
                                    ? (result['data'] as Map<String, dynamic>)
                                    : contractPayload;
                                onCreated(createdData);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.info500,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(isSubmitting ? 'hrm_modals.profile.dang_tao'.tr() : 'common.confirm'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 5. MODAL: TẢI LÊN TÀI LIỆU / GIẤY TỜ
  // ==========================================
void _showUploadDocumentModal(
    BuildContext context, {
    required String title,
    required String docType,
    String? employeeId,
    required Function(String fileName) onUploaded,
  }) {
    String? pickedName;
    String? pickedPath;
    bool isUploading = false;

    showAppModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('hrm_modals.profile.tai_len_title'.tr(args: {'title': title}), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  try {
                    final picked = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
                    );
                    if (picked != null) {
                      setModalState(() {
                        pickedName = picked.name;
                        pickedPath = picked.path;
                      });
                    }
                  } catch (_) {
                    setModalState(() {
                      pickedName = '${docType.toLowerCase()}_file.jpg';
                    });
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: WebPalette.neutral400, style: BorderStyle.solid),
                  ),
                  child: Column(
                    children: [
                      Icon(pickedName != null ? Icons.check_circle_outline : Icons.cloud_upload_outlined, size: 36, color: pickedName != null ? WebPalette.success600X059669 : WebPalette.info500),
                      const SizedBox(height: 8),
                      Text(
                        pickedName != null ? 'hrm_modals.profile.da_chon_tep_picked_name'.tr(args: {'picked_name': pickedName}) : 'hrm_modals.profile.cham_de_chon_anh_tep_pdf'.tr(),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: pickedName != null ? WebPalette.success600X059669 : WebPalette.neutral700),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text('hrm_modals.profile.dinh_dang_ho_tro_jpg_png'.tr(), style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: isUploading
                    ? null
                    : () async {
                        setModalState(() => isUploading = true);
                        final messenger = ScaffoldMessenger.of(context);
                        final fileName = pickedName ?? '${docType.toLowerCase()}_uploaded.jpg';

                        if (pickedPath != null) {
                          await _service.uploadHrmAttachment(
                            filePath: pickedPath!,
                            fileName: fileName,
                            documentType: docType,
                            employeeId: employeeId,
                          );
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        onUploaded(fileName);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('hrm_modals.profile.da_tai_len_file_name_cho'.tr(args: {'file_name': fileName, 'title': title})),
                            backgroundColor: WebPalette.success600X059669,
                          ),
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.neutral900,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(isUploading ? 'hrm_modals.profile.dang_tai_len'.tr() : 'hrm_modals.profile.xac_nhan_tai_len'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
