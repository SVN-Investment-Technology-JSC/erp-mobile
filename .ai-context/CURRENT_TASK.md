# BÁO CÁO NHIỆM VỤ: ĐỒNG BỘ 100% MODULE QUY TRÌNH (PROCEDURE ENGINE) MOBILE ↔ WEB

## 1. [Mục tiêu]
Hoàn tất đồng bộ toàn diện toàn bộ hạng mục P0, P1, P2 của module **Quy trình (`Procedure Engine`)** trên Mobile khớp 1:1 với bản Web (`origin/feat/procedure-case-screen-finance-workspace`):
- **Nhóm P0 (Sửa lỗi lệch & bổ sung cốt lõi):**
  - Sửa lỗi badge `⚡ Chờ bạn xử lý` hiện nhầm ở tab `Đang theo dõi` / `Bạn đã xử lý`: đổi sang `isMyActive`, hiển thị `Chờ <Tên người duyệt>` khi chưa tới lượt.
  - Nối chức năng chọn & tải tệp thực tế `+ Thêm tệp` (3 bước signed URL: `POST /attachments` → `PUT uploadUrl` → `POST /complete`) ở cả bước đang thực hiện và tab `Tệp & tài liệu`.
  - Bổ sung hộp thoại **Chọn bước trả lại** (`returnToStepId`) khi `returnTargetStepIds` có nhiều bước.
  - Bổ sung 2 kiểu trường `date` (`showDatePicker`) và `file` (chọn nhiều từ tệp đính kèm), nút **Lưu nháp** (`PUT /attribute-values`), kiểm tra trường bắt buộc trước khi duyệt/hoàn tất và hiển thị thông báo lỗi cụ thể từ máy chủ.
- **Nhóm P1 (Tính năng quản trị & tiến trình nâng cao):**
  - **Gom nhóm hồ sơ theo Dự án** (có thu gọn/mở rộng từng dự án, mặc định bật như Web).
  - **Đổi dự án / công việc** (`POST /workspace-relink`) trên header chi tiết hồ sơ khi `canRelinkWorkspace == true`.
  - **Huỷ hiệu lực** (`POST /reverse`) hồ sơ đã hoàn thành kèm lý do & tuỳ chọn lập hồ sơ điều chỉnh.
  - **Tiến độ từng pha/người trong bước** (`ProcedureStepPeopleProgress`) & **Thẻ quyết định rẽ nhánh** (`ProcedureDecisionCard`).
- **Nhóm P2 (WBS, Thao tác nhanh & Hàng loạt, Điều hướng, Live Refresh):**
  - **Phân rã công việc WBS / Subtasks** (`ProcedureSubtasksInlinePanel`) cho vai `E` kèm nút Hoàn tất / Huỷ đầu việc.
  - **Thao tác nhanh trên thẻ** (`Duyệt`, `Hoàn tất`, `Hoàn duyệt`) & **Chọn duyệt / từ chối hàng loạt** (`POST /instances/bulk-action`).
  - **Vào thẳng Hồ sơ xử lý** (`initialTab = 1`) đồng bộ Web bỏ trang Tổng quan cũ.
  - **Tự động làm mới nền 15 giây** (`_liveRefreshTimer`) có giải phóng `dispose()`.

---

## 2. [Files đã sửa / tạo mới & Trạng thái]
- **`lib/models/procedure_models.dart`** [DONE - 1.115 dòng]:
  - Bổ sung `canManageSubtasks`, `canRelinkWorkspace`, `mySubtaskIds` vào `ProcedureRuntimeAuthorization`.
  - Bổ sung `ProcedureWorkspaceLinkInfo`, `ProcedureSubtaskItem`, `ProcedureGatewayDecision`.
  - Cập nhật `ProcedureInstance`: parse `workspaceLink`, `workspaceProject`, `subtasks`, `decisions`; sửa `isActionable => isMyActive()`; thêm `projectGroupKey`, `projectGroupLabel`, `waitingSummaryLabel`.
- **`lib/screens/procedure/services/procedure_runtime_api.dart`** [DONE - Mới tạo, 292 dòng]:
  - Triển khai đầy đủ API: `applyAction`, `saveAttributeValues`, `uploadAttachment` (3-step signed URL), `relinkWorkspace`, `reverseInstance`, `bulkAction`, `completeSubtask`, `cancelSubtask`.
- **`lib/screens/procedure/components/procedure_attribute_form.dart`** [DONE - 1.142 dòng]:
  - Bổ sung trường `date`, `file`, nút `Lưu nháp` (`onSaveDraft`), và hàm `ProcedureAttributeForm.validateRequired(...)`.
- **`lib/screens/procedure/components/procedure_admin_dialogs.dart`** [DONE - Mới tạo, 436 dòng]:
  - `showProcedureReturnStepDialog`, `showProcedureRelinkDialog`, `showProcedureReverseDialog`.
- **`lib/screens/procedure/components/procedure_step_extras.dart`** [DONE - Mới tạo, 366 dòng]:
  - `ProcedureStepPeopleProgress`, `ProcedureDecisionCard`, `ProcedureSubtasksInlinePanel`.
- **`lib/screens/procedure/components/procedure_instance_detail_sheet.dart`** [DONE - 1.481 dòng]:
  - Nối upload tệp thực tế, Lưu nháp, validate trường bắt buộc, Chọn bước trả lại, Đổi dự án, Huỷ hiệu lực, Tiến độ từng pha, WBS và Thẻ rẽ nhánh.
- **`lib/screens/procedure/components/procedure_instances_view.dart`** [DONE - 668 dòng]:
  - Sửa badge `Chờ bạn xử lý` / `Chờ <Tên>`, thêm thao tác nhanh trên thẻ (`Duyệt` / `Hoàn tất` / `Hoàn duyệt`) và chế độ chọn hàng loạt.
- **`lib/screens/procedure_screen.dart`** [DONE - 651 dòng]:
  - Mặc định vào thẳng tab Hồ sơ xử lý (`initialTab = 1`), gom nhóm theo Dự án, thanh thao tác hàng loạt, và tự động làm mới nền 15 giây.
- **`assets/translations/vi.json` & `en.json`** [DONE]:
  - Bổ sung đầy đủ 31 khóa đa ngôn ngữ mới cho cả Tiếng Việt và Tiếng Anh.

---

## 3. [Kiểm thử & Chất lượng (Quality Gate)]
- Toàn bộ files đều tuân thủ nghiêm ngặt **Rule 4.1 Hard Limit (< 1.500 dòng)**.
- JSON đa ngôn ngữ (`vi.json`, `en.json`) hợp lệ 100%.

---

## 4. [Cảnh báo không được sửa]
- Không gộp `procedure_admin_dialogs.dart` hoặc `procedure_step_extras.dart` vào `procedure_instance_detail_sheet.dart` (tránh vượt ngưỡng 1.500 dòng).
- Giữ `ProcedureInstance.isActionable => isMyActive()` để đồng bộ 1:1 với Web.
