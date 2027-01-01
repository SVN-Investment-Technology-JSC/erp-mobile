import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../../core/utils/vn_phone.dart';
import '../../../auth/data/services/password_recovery_api.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'recovery_email_section.dart';

/// NHÂN VIÊN ERP BẮT BUỘC cập nhật SỐ DI ĐỘNG (Hồ sơ cá nhân) + EMAIL CÁ NHÂN đã xác nhận (docs/connect-chat-nhu-zalo.md mục 7): người ngoài
/// tìm số này để nhắn trên ERP Connect, email để khôi phục mật khẩu. Mỗi lần mở app (phiên nhân viên) kiểm lại tới khi đủ.
/// - Không có phân hệ Nhân sự / không có hồ sơ / không quyền xem (403/404) → bỏ qua phần số.
/// - Không có quyền tự sửa hồ sơ (403 khi lưu) → báo "Liên hệ bộ phận nhân sự để cập nhật số", cho đi tiếp.
/// - Máy chủ chưa có email cá nhân (404) hoặc chưa cấu hình gửi thư → bỏ qua phần email (không nhốt người dùng).

/// Số di động trong Hồ sơ cá nhân (`GET /api/hrm/v1/my-profile` → `{ data: profile }`, `profile.phone`).
class StaffProfilePhone {
  const StaffProfilePhone({required this.applicable, this.phone});

  /// Có hồ sơ để cập nhật (false: 403/404/lỗi → không chặn).
  final bool applicable;
  final String? phone;

  /// Cần cập nhật: có hồ sơ mà chưa có số / số không phải di động Việt Nam.
  bool get missing => applicable && normalizeVnPhone(phone) == null;
}

enum StaffPhoneSaveStatus { ok, forbidden, invalid, failed }

class StaffPhoneSaveResult {
  const StaffPhoneSaveResult(this.status, {this.message});
  final StaffPhoneSaveStatus status;
  final String? message;
}

/// Đọc / lưu số di động của chính mình (Hồ sơ cá nhân HRM). Test gán [debugOverride].
class StaffContactGateApi {
  StaffContactGateApi({Dio? dio}) : _dioOverride = dio;

  static StaffContactGateApi? debugOverride;
  static StaffContactGateApi? _live;
  static StaffContactGateApi get instance => debugOverride ?? (_live ??= StaffContactGateApi());

  final Dio? _dioOverride;
  Dio? _dio;

  Dio get _client {
    final o = _dioOverride;
    if (o != null) return o;
    return _dio ??= () {
      final d = Dio(BaseOptions(baseUrl: AuthProvider.authBaseUrl, connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 15)));
      ApiClientHelper.configureDio(d);
      return d;
    }();
  }

  static bool _ok(int? s) => s != null && s < 500;

  Future<StaffProfilePhone> loadPhone() async {
    try {
      final res = await _client.get<Object?>('/api/hrm/v1/my-profile', options: Options(validateStatus: _ok));
      if (res.statusCode != 200) return const StaffProfilePhone(applicable: false);
      final body = res.data;
      final data = body is Map ? (body['data'] is Map ? body['data'] as Map : body) : null;
      if (data == null) return const StaffProfilePhone(applicable: false);
      final phone = data['phone']?.toString().trim();
      return StaffProfilePhone(applicable: true, phone: (phone ?? '').isEmpty ? null : phone);
    } catch (_) {
      // Mạng / máy chủ lỗi: không chặn (lần mở app sau kiểm lại).
      return const StaffProfilePhone(applicable: false);
    }
  }

  Future<StaffPhoneSaveResult> savePhone(String phone) async {
    try {
      final res = await _client.patch<Object?>(
        '/api/hrm/v1/my-profile',
        data: {'phone': localVnPhone(phone) ?? phone.trim()},
        options: Options(validateStatus: _ok, headers: {'Content-Type': 'application/json'}),
      );
      final code = res.statusCode ?? 0;
      if (code == 200 || code == 204) return const StaffPhoneSaveResult(StaffPhoneSaveStatus.ok);
      if (code == 403) return const StaffPhoneSaveResult(StaffPhoneSaveStatus.forbidden);
      final body = res.data;
      final message = body is Map ? body['message']?.toString() : null;
      if (code == 400) return StaffPhoneSaveResult(StaffPhoneSaveStatus.invalid, message: message);
      return StaffPhoneSaveResult(StaffPhoneSaveStatus.failed, message: message);
    } catch (_) {
      return const StaffPhoneSaveResult(StaffPhoneSaveStatus.failed);
    }
  }
}

/// Kiểm và (khi thiếu) mở hộp "Cập nhật thông tin" không đóng được. Gọi sau khi vào màn chính của nhân viên.
class StaffContactGate {
  StaffContactGate._();

  /// Tắt khi test màn khác không liên quan.
  static bool enabled = true;
  static bool _running = false;

  @visibleForTesting
  static void debugReset() => _running = false;

  static Future<void> check(BuildContext context, {AuthProvider? auth}) async {
    final a = auth ?? AuthProvider.instance;
    if (!enabled || _running || a == null || !a.isLoggedIn || a.isCustomerSession) return;
    _running = true;
    try {
      final phone = await StaffContactGateApi.instance.loadPhone();
      var needEmail = false;
      try {
        final status = await PasswordRecoveryApi.instance.getRecoveryEmail();
        needEmail = !status.verified;
      } on RecoveryApiException {
        needEmail = false;
      } catch (_) {
        needEmail = false;
      }
      if (!phone.missing && !needEmail) return;
      if (!context.mounted) return;
      await Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => StaffContactGateScreen(needPhone: phone.missing, needEmail: needEmail, initialPhone: phone.phone),
      ));
    } finally {
      _running = false;
    }
  }
}

/// Hộp "Cập nhật thông tin": Số di động (lưu `0366820736`) + Email cá nhân (nhập → mã → xác nhận, dùng lại [RecoveryEmailSection]).
/// Đủ cả hai (hoặc phần nào không làm được thì bỏ qua) thì hiện "Tiếp tục".
class StaffContactGateScreen extends StatefulWidget {
  const StaffContactGateScreen({super.key, required this.needPhone, required this.needEmail, this.initialPhone, this.recoveryApi});
  final bool needPhone;
  final bool needEmail;
  final String? initialPhone;
  final PasswordRecoveryApi? recoveryApi;

  @override
  State<StaffContactGateScreen> createState() => _StaffContactGateScreenState();
}

class _StaffContactGateScreenState extends State<StaffContactGateScreen> {
  late final TextEditingController _phone = TextEditingController(text: (widget.initialPhone ?? '').trim());
  late bool _phoneDone = !widget.needPhone;
  late bool _emailDone = !widget.needEmail;
  String? _savedPhone;
  String? _phoneError;
  String? _phoneNote;
  bool _saving = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _savePhone() async {
    final local = localVnPhone(_phone.text);
    if (local == null) {
      setState(() => _phoneError = 'Số điện thoại không hợp lệ');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _phoneError = null;
      _phoneNote = null;
    });
    final r = await StaffContactGateApi.instance.savePhone(local);
    if (!mounted) return;
    setState(() {
      _saving = false;
      switch (r.status) {
        case StaffPhoneSaveStatus.ok:
          _phoneDone = true;
          _savedPhone = local;
        case StaffPhoneSaveStatus.forbidden:
          // Không có quyền tự sửa hồ sơ: báo ngắn, cho đi tiếp.
          _phoneDone = true;
          _phoneNote = 'Liên hệ bộ phận nhân sự để cập nhật số';
        case StaffPhoneSaveStatus.invalid:
          _phoneError = r.message ?? 'Số điện thoại không hợp lệ';
        case StaffPhoneSaveStatus.failed:
          _phoneError = r.message ?? 'Chưa lưu được. Thử lại';
      }
    });
  }

  void _onEmailStatus(RecoveryEmailStatus status) {
    if (!status.verified || _emailDone) return;
    setState(() => _emailDone = true);
  }

  void _onEmailUnavailable() {
    if (_emailDone) return;
    setState(() => _emailDone = true);
  }

  Widget _section({required IconData icon, required String title, required bool done, required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: WebPalette.neutral200)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: WebPalette.neutral500),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900))),
                if (done) const Icon(LucideIcons.circleCheck, size: 18, color: WebPalette.success600X059669),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phoneDone && _emailDone,
      child: Scaffold(
        key: const Key('staffContactGate'),
        backgroundColor: WebPalette.neutral50,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Cập nhật thông tin'),
          backgroundColor: Colors.white,
          foregroundColor: WebPalette.neutral900,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  if (widget.needPhone)
                    _section(
                      icon: LucideIcons.smartphone,
                      title: 'Số di động',
                      done: _phoneDone,
                      child: _phoneDone
                          ? Text(
                              _phoneNote ?? _savedPhone ?? '',
                              key: Key(_phoneNote == null ? 'staffGatePhoneSaved' : 'staffGatePhoneNote'),
                              style: TextStyle(fontSize: 14, color: _phoneNote == null ? WebPalette.neutral900 : WebPalette.warning700Xb45309, fontWeight: FontWeight.w600),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  key: const Key('staffGatePhone'),
                                  controller: _phone,
                                  keyboardType: TextInputType.phone,
                                  autofillHints: const [AutofillHints.telephoneNumber],
                                  onChanged: (_) => _phoneError == null ? null : setState(() => _phoneError = null),
                                  onSubmitted: (_) => _saving ? null : _savePhone(),
                                  decoration: InputDecoration(
                                    hintText: '0366820736',
                                    errorText: _phoneError,
                                    isDense: true,
                                    filled: true,
                                    fillColor: WebPalette.neutral50,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                FilledButton(
                                  key: const Key('staffGatePhoneSave'),
                                  onPressed: _saving ? null : _savePhone,
                                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                                  child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Lưu'),
                                ),
                              ],
                            ),
                    ),
                  if (widget.needEmail)
                    _section(
                      icon: LucideIcons.mail,
                      title: 'Email cá nhân',
                      done: _emailDone,
                      child: RecoveryEmailSection(api: widget.recoveryApi, onStatus: _onEmailStatus, onUnavailable: _onEmailUnavailable),
                    ),
                  if (_phoneDone && _emailDone)
                    FilledButton(
                      key: const Key('staffGateContinue'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                      child: const Text('Tiếp tục'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
