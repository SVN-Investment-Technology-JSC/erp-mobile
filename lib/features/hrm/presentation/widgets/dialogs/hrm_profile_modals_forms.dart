part of 'hrm_profile_modals.dart';

  // =========================================================================
  // 2. MODAL: THÊM BẰNG CẤP, CHỨNG CHỈ (Khớp 100% Modal Hồ sơ & Thu nhập)
  // =========================================================================
void _showAddQualificationModal(
    BuildContext context, {
    String? employeeId,
    Map<String, dynamic>? editItem,
    int? editIndex,
    required Function(Map<String, dynamic>) onAdded,
  }) {
    String selectedType = editItem?['type']?.toString() ?? 'DEGREE';
    final nameCtrl = TextEditingController(text: editItem?['name']?.toString() ?? '');
    final levelCtrl = TextEditingController(text: editItem?['level']?.toString() ?? '');
    final majorCtrl = TextEditingController(text: editItem?['major']?.toString() ?? '');
    final issuerCtrl = TextEditingController(text: editItem?['issuer']?.toString() ?? editItem?['institution']?.toString() ?? '');
    final numberCtrl = TextEditingController(text: editItem?['number']?.toString() ?? editItem?['certificateNumber']?.toString() ?? '');
    final issuedDateCtrl = TextEditingController(text: editItem?['issuedDate']?.toString() ?? '');
    final effectiveFromCtrl = TextEditingController(text: editItem?['effectiveFrom']?.toString() ?? editItem?['issueDate']?.toString() ?? '');
    final expiryDateCtrl = TextEditingController(text: editItem?['expiryDate']?.toString() ?? '');
    final gradeCtrl = TextEditingController(text: editItem?['grade']?.toString() ?? '');
    final reasonCtrl = TextEditingController(text: editItem?['reason']?.toString() ?? '');
    String? attachedFileName = editItem?['fileName']?.toString();
    String? attachedFilePath;
    bool isSaving = false;

    final typeOptions = {
      'DEGREE': 'hrm_modals.profile.bang_cap'.tr(),
      'CERTIFICATE': 'hrm_modals.profile.chung_chi'.tr(),
      'LANGUAGE': 'hrm_modals.profile.ngoai_ngu'.tr(),
      'PROFESSIONAL': 'hrm_modals.profile.chung_chi_nghe_nghiep'.tr(),
      'PASSPORT': 'hrm_modals.profile.ho_chieu'.tr(),
      'WORK_PERMIT': 'hrm_modals.profile.giay_phep_lao_dong'.tr(),
      'LICENSE': 'hrm_modals.profile.giay_phep_hanh_nghe'.tr(),
      'OTHER': 'hrm_modals.profile.khac'.tr(),
    };

    Future<void> pickDate(TextEditingController ctrl) async {
      DateTime initial = DateTime.now();
      if (ctrl.text.isNotEmpty) {
        try {
          initial = DateTime.parse(ctrl.text.replaceAll('/', '-'));
        } catch (_) {}
      }
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(1960),
        lastDate: DateTime(2040),
      );
      if (picked != null) {
        ctrl.text = DateFormat('dd/MM/yyyy').format(picked);
      }
    }

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(modalCtx).size.height * 0.9,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 18,
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    editItem != null ? 'hrm_modals.profile.cap_nhat_bang_cap_chung_chi'.tr() : 'hrm_modals.profile.them_bang_cap_chung_chi'.tr(),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close, size: 20)),
                ],
              ),
              const Divider(color: WebPalette.neutral200, height: 1),
              const SizedBox(height: 12),

              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Row 1: Loại & Tên
                      Text('hrm_modals.profile.loai_2'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                      const SizedBox(height: 4),
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: selectedType,
                            isExpanded: true,
                            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900, fontWeight: FontWeight.w600),
                            items: typeOptions.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => selectedType = val);
                              }
                            },
                          ),
                        ),
                      ),

                      _buildFormInputField(label: 'hrm_modals.profile.ten'.tr(), controller: nameCtrl, hintText: 'hrm_modals.profile.nhap_ten_bang_cap_chung_chi'.tr()),
                      const SizedBox(height: 10),

                      // Row 2: Trình độ & Chuyên ngành
                      Row(
                        children: [
                          Expanded(child: _buildFormInputField(label: 'hrm_modals.profile.trinh_do'.tr(), controller: levelCtrl, hintText: 'hrm_modals.profile.vi_du_dai_hoc_thac_si'.tr())),
                          const SizedBox(width: 10),
                          Expanded(child: _buildFormInputField(label: 'hrm_modals.profile.chuyen_nganh'.tr(), controller: majorCtrl, hintText: 'hrm_modals.profile.vi_du_quan_tri_cntt'.tr())),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Row 3: Nơi cấp & Số hiệu
                      Row(
                        children: [
                          Expanded(child: _buildFormInputField(label: 'hrm_modals.profile.noi_cap'.tr(), controller: issuerCtrl, hintText: 'hrm_modals.profile.co_so_dao_tao_to_chuc'.tr())),
                          const SizedBox(width: 10),
                          Expanded(child: _buildFormInputField(label: 'hrm_modals.profile.so_hieu'.tr(), controller: numberCtrl, hintText: 'hrm_modals.profile.ma_so_chung_chi'.tr())),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Row 4: Ngày cấp & Hiệu lực từ
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                await pickDate(issuedDateCtrl);
                                setModalState(() {});
                              },
                              child: IgnorePointer(
                                child: _buildFormInputField(
                                  label: 'hrm_modals.profile.ngay_cap'.tr(),
                                  controller: issuedDateCtrl,
                                  hintText: 'dd/mm/yyyy',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                await pickDate(effectiveFromCtrl);
                                setModalState(() {});
                              },
                              child: IgnorePointer(
                                child: _buildFormInputField(
                                  label: 'hrm_modals.profile.hieu_luc_tu'.tr(),
                                  controller: effectiveFromCtrl,
                                  hintText: 'dd/mm/yyyy',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Row 5: Ngày hết hạn & Xếp loại
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                await pickDate(expiryDateCtrl);
                                setModalState(() {});
                              },
                              child: IgnorePointer(
                                child: _buildFormInputField(
                                  label: 'hrm_modals.profile.ngay_het_han'.tr(),
                                  controller: expiryDateCtrl,
                                  hintText: 'dd/mm/yyyy',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: _buildFormInputField(label: 'hrm_modals.profile.xep_loai'.tr(), controller: gradeCtrl, hintText: 'hrm_modals.profile.vi_du_gioi_kha_a'.tr())),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Row 6: Tệp đính kèm
                      Text('hrm_modals.profile.tep_dinh_kem_khong_bat_buoc'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                      const SizedBox(height: 2),
                      Text('hrm_modals.profile.pdf_png_jpeg_webp_toi_da'.tr(), style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
                      const SizedBox(height: 4),
                      InkWell(
                        onTap: () async {
                          try {
                            final picked = await FilePicker.pickFile(
                              type: FileType.custom,
                              allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
                            );
                            if (picked != null) {
                              setModalState(() {
                                attachedFileName = picked.name;
                                attachedFilePath = picked.path;
                              });
                            }
                          } catch (_) {}
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.neutral200),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                attachedFileName != null ? Icons.attach_file_rounded : Icons.cloud_upload_outlined,
                                size: 18,
                                color: attachedFileName != null ? WebPalette.info500 : WebPalette.neutral500,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  attachedFileName != null ? attachedFileName! : 'hrm_modals.profile.chon_tep_khong_co_tep_nao'.tr(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: attachedFileName != null ? WebPalette.neutral900 : WebPalette.neutral400,
                                    fontWeight: attachedFileName != null ? FontWeight.bold : FontWeight.normal,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (attachedFileName != null)
                                const Icon(Icons.check_circle_rounded, size: 16, color: WebPalette.success600X059669),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Row 7: Lý do thay đổi
                      _buildFormInputField(label: 'hrm_modals.profile.ly_do_thay_doi'.tr(), controller: reasonCtrl, hintText: 'hrm_modals.profile.vd_bo_sung_van_bang_moi'.tr()),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // Action Buttons: Hủy & Gửi đơn
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      side: const BorderSide(color: WebPalette.neutral300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text('common.cancel'.tr(), style: TextStyle(color: WebPalette.neutral600, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('hrm_modals.profile.vui_long_nhap_ten_bang_cap'.tr()), behavior: SnackBarBehavior.floating),
                              );
                              return;
                            }
                            setModalState(() => isSaving = true);
                            final messenger = ScaffoldMessenger.of(context);

                            final empId = employeeId;
                            String? attachmentId;
                            if (attachedFilePath != null && attachedFileName != null) {
                              attachmentId = await _service.uploadHrmAttachment(
                                filePath: attachedFilePath!,
                                fileName: attachedFileName!,
                                documentType: 'QUALIFICATION',
                                employeeId: empId,
                              );
                            }

                            final qualPayload = {
                              'type': selectedType,
                              'name': nameCtrl.text.trim(),
                              if (levelCtrl.text.trim().isNotEmpty) 'level': levelCtrl.text.trim(),
                              if (majorCtrl.text.trim().isNotEmpty) 'major': majorCtrl.text.trim(),
                              if (issuerCtrl.text.trim().isNotEmpty) 'institution': issuerCtrl.text.trim(),
                              if (numberCtrl.text.trim().isNotEmpty) 'certificateNumber': numberCtrl.text.trim(),
                              if (issuedDateCtrl.text.trim().isNotEmpty) 'issuedDate': issuedDateCtrl.text.trim(),
                              if (effectiveFromCtrl.text.trim().isNotEmpty) 'effectiveFrom': effectiveFromCtrl.text.trim(),
                              if (expiryDateCtrl.text.trim().isNotEmpty) 'expiryDate': expiryDateCtrl.text.trim(),
                              if (gradeCtrl.text.trim().isNotEmpty) 'grade': gradeCtrl.text.trim(),
                              'attachmentId': ?attachmentId,
                            };

                            if (empId != null && empId.isNotEmpty) {
                              if (editItem != null && editItem['id'] != null) {
                                await _service.submitProfileDocumentChanges(
                                  documentChanges: [
                                    {
                                      'op': 'UPDATE_QUALIFICATION',
                                      'id': editItem['id'].toString(),
                                      'qualification': qualPayload,
                                    }
                                  ],
                                  employeeId: empId,
                                  reason: reasonCtrl.text.trim().isNotEmpty ? reasonCtrl.text.trim() : 'hrm_modals.profile.cap_nhat_bang_cap_chung_chi_2'.tr(),
                                );
                              } else {
                                await _service.submitProfileDocumentChanges(
                                  documentChanges: [
                                    {
                                      'op': 'ADD_QUALIFICATION',
                                      'qualification': qualPayload,
                                    }
                                  ],
                                  employeeId: empId,
                                  reason: reasonCtrl.text.trim().isNotEmpty ? reasonCtrl.text.trim() : 'hrm_modals.profile.them_bang_cap_chung_chi_tu'.tr(),
                                );
                              }
                            }

                            final item = {
                              'id': editItem?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
                              'type': selectedType,
                              'typeName': typeOptions[selectedType] ?? selectedType,
                              'name': nameCtrl.text.trim(),
                              'level': levelCtrl.text.trim(),
                              'major': majorCtrl.text.trim(),
                              'issuer': issuerCtrl.text.trim(),
                              'institution': issuerCtrl.text.trim(),
                              'number': numberCtrl.text.trim(),
                              'certificateNumber': numberCtrl.text.trim(),
                              'issuedDate': issuedDateCtrl.text.trim(),
                              'effectiveFrom': effectiveFromCtrl.text.trim(),
                              'issueDate': effectiveFromCtrl.text.trim(),
                              'expiryDate': expiryDateCtrl.text.trim(),
                              'grade': gradeCtrl.text.trim(),
                              'reason': reasonCtrl.text.trim(),
                              'fileName': attachedFileName,
                            };

                            if (ctx.mounted) Navigator.pop(ctx);
                            onAdded(item);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(editItem != null ? 'hrm_modals.profile.da_cap_nhat_bang_cap_chung'.tr() : 'hrm_modals.profile.da_gui_don_va_dong_bo'.tr()),
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: WebPalette.success600X059669,
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: Text(isSaving ? 'hrm_modals.profile.dang_gui'.tr() : 'hrm_modals.profile.gui_don'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 3. MODAL: THÊM NGƯỜI THÂN (Khớp 100% Modal Hồ sơ & Thu nhập)
  // =========================================================================
void _showAddDependentModal(
    BuildContext context, {
    String? employeeId,
    required Function(Map<String, dynamic>) onAdded,
  }) {
    final nameCtrl = TextEditingController();
    final relationCtrl = TextEditingController();
    final dobCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final taxCtrl = TextEditingController();
    bool isSaving = false;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 18,
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'hrm_modals.profile.them_nguoi_than_giam_tru_gia'.tr(),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close, size: 20)),
                ],
              ),
              const Divider(color: WebPalette.neutral200),
              const SizedBox(height: 8),
              _buildFormInputField(label: 'hrm_modals.profile.ho_va_ten_nguoi_than'.tr(), controller: nameCtrl, hintText: 'hrm_modals.profile.vi_du_nguyen_van_a'.tr()),
              const SizedBox(height: 10),
              _buildFormInputField(label: 'hrm_modals.profile.moi_quan_he_2'.tr(), controller: relationCtrl, hintText: 'hrm_modals.profile.vi_du_vo_chong_con_bo'.tr()),
              const SizedBox(height: 10),
              _buildFormInputField(label: 'hrm_modals.profile.ngay_sinh_dd_mm_yyyy'.tr(), controller: dobCtrl, hintText: '01/01/2000'),
              const SizedBox(height: 10),
              _buildFormInputField(label: 'hrm_modals.profile.so_dien_thoai_2'.tr(), controller: phoneCtrl, hintText: '0901234567', keyboardType: TextInputType.phone),
              const SizedBox(height: 10),
              _buildFormInputField(label: 'hrm_modals.profile.ma_so_thue_neu_co'.tr(), controller: taxCtrl, hintText: '8492019283'),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || relationCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('hrm_modals.profile.vui_long_nhap_day_du_ho'.tr()), behavior: SnackBarBehavior.floating),
                            );
                            return;
                          }
                          setModalState(() => isSaving = true);
                          final messenger = ScaffoldMessenger.of(context);
                          final newDep = {
                            'id': DateTime.now().millisecondsSinceEpoch.toString(),
                            'fullName': nameCtrl.text.trim(),
                            'relationship': relationCtrl.text.trim(),
                            'dateOfBirth': dobCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim(),
                            'taxCode': taxCtrl.text.trim(),
                          };
                          if (employeeId != null && employeeId.isNotEmpty) {
                            await _service.createEmployeeDependent(employeeId, newDep);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          onAdded(newDep);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('hrm_modals.profile.da_them_nguoi_than_thanh_cong'.tr()),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: WebPalette.success600X059669,
                            ),
                          );
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(isSaving ? 'hrm_modals.profile.dang_luu'.tr() : 'hrm_modals.profile.luu_nguoi_than'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
