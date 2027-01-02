import '../../../../core/utils/vn_phone.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../data/api/connect_http.dart';
import '../../data/api/connect_partner_api.dart';
import '../../data/connect_partner_push.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_partner.dart';
import '../../domain/connect_partner_merge.dart';

/// Lời gọi route riêng của cầu nối (`/api/platform/v1/connect/partner/<path>`, thẻ NHÂN VIÊN: Bearer, không cần CSRF).
typedef ConnectPartnerMergeSend = Future<dynamic> Function(String method, String path, {Object? data});

/// `POST partner/merge-preview` và `POST partner/merge` (docs/connect-tai-khoan-erp.md mục 3.6). Lỗi máy chủ ném [ConnectApiException].
class ConnectPartnerMergeApi {
  const ConnectPartnerMergeApi(this.send);
  final ConnectPartnerMergeSend send;

  /// Thay nguồn khi thử nghiệm.
  static ConnectPartnerMergeApi? Function()? debugOverride;

  /// API thật theo cầu nối đang dùng; bản giả (không có máy chủ) thì null → không hiện mục "Gộp tài khoản khách".
  static ConnectPartnerMergeApi? resolve() {
    final o = debugOverride;
    if (o != null) return o();
    final partner = (ConnectServices.instance..ensureReady()).partner;
    if (partner is! ApiConnectPartnerRepository) return null;
    return ConnectPartnerMergeApi((method, path, {data}) => partner.api.call(method, '$kConnectPartnerRoot/$path', data: data));
  }

  static Map<String, Object> _body(String phone, String password) => {'phone': normalizeVnPhone(phone) ?? phone.trim(), 'password': password};

  Future<ConnectPartnerMergePreview> preview(String phone, String password) async =>
      ConnectPartnerMergePreview.fromJson(asMap(await send('POST', 'merge-preview', data: _body(phone, password))));

  Future<ConnectPartnerMergeResult> merge(String phone, String password) async =>
      ConnectPartnerMergeResult.fromJson(asMap(await send('POST', 'merge', data: _body(phone, password))));
}

/// Mở màn "Gộp tài khoản khách" (tab Khách hàng ⋯). Trả `true` khi đã gộp (danh sách doanh nghiệp đổi).
Future<bool> openConnectPartnerMerge(BuildContext context, {ConnectPartnerMergeApi? api, ConnectPartnerRepository? partner, VoidCallback? onMerged}) async {
  final resolved = api ?? ConnectPartnerMergeApi.resolve();
  if (resolved == null) return false;
  final done = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => ConnectPartnerMergeScreen(api: resolved, partner: partner, onMerged: onMerged)),
  );
  return done == true;
}

/// Số + mật khẩu của tài khoản SĐT (người dùng tự gõ, không lưu) → xem trước doanh nghiệp → Gộp. Xong thì tải lại doanh nghiệp mình là khách và đăng
/// ký thông báo đẩy cho các doanh nghiệp mới (mục 3.3).
class ConnectPartnerMergeScreen extends StatefulWidget {
  const ConnectPartnerMergeScreen({super.key, required this.api, this.partner, this.onMerged});
  final ConnectPartnerMergeApi api;
  final ConnectPartnerRepository? partner;
  final VoidCallback? onMerged;

  @override
  State<ConnectPartnerMergeScreen> createState() => _ConnectPartnerMergeScreenState();
}

class _ConnectPartnerMergeScreenState extends State<ConnectPartnerMergeScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;
  bool _busy = false;
  String? _error;
  ConnectPartnerMergePreview? _preview;
  List<ConnectPartnerMergeCompany> _conflicts = const [];

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _filled => _phone.text.trim().isNotEmpty && _password.text.isNotEmpty;

  String _errorOf(Object e) => e is ConnectApiException
      ? connectPartnerMergeError(status: e.status, code: e.code, message: e.message, network: e.network)
      : 'Không gộp được tài khoản, thử lại sau.';

  void _edited() {
    // Đổi số / mật khẩu thì bản xem trước cũ không còn đúng.
    if (_preview != null || _error != null) {
      setState(() {
        _preview = null;
        _error = null;
        _conflicts = const [];
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _check() async {
    if (!_filled || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await widget.api.preview(_phone.text, _password.text);
      if (!mounted) return;
      setState(() {
        _preview = p;
        _conflicts = p.conflicts;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errorOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _merge() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.api.merge(_phone.text, _password.text);
      // Doanh nghiệp mới hiện ngay ở tab Khách hàng: tải lại danh sách doanh nghiệp + đăng ký thông báo đẩy cho từng doanh nghiệp (không phải công ty mình).
      final partner = widget.partner ?? (ConnectServices.instance..ensureReady()).partner;
      unawaited(partner.tenants(force: true).then((_) {}, onError: (Object _) {}));
      for (final c in r.companies) {
        if (!c.ownCompany) unawaited(ConnectPartnerPush.instance.registerTenant(c.tenantCode, tenantName: c.tenantName));
      }
      if (partner is ApiConnectPartnerRepository) partner.refreshRooms();
      widget.onMerged?.call();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(r.already ? 'Tài khoản đã được gộp trước đó.' : 'Đã gộp tài khoản khách.'), behavior: SnackBarBehavior.floating),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final body = e is ConnectApiException ? e.body : null;
      setState(() {
        _error = _errorOf(e);
        if (body != null && body['conflicts'] is List) _conflicts = ConnectPartnerMergeCompany.listOf(body['conflicts']);
        _busy = false;
      });
    }
  }

  Widget _company(ConnectPartnerMergeCompany c, {bool conflict = false}) => ListTile(
    key: Key('mergeCompany_${c.tenantCode}${conflict ? '_conflict' : ''}'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(conflict ? LucideIcons.triangleAlert : LucideIcons.building2, size: 20, color: conflict ? WebPalette.danger500 : WebPalette.neutral500),
    title: Text(c.tenantName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    trailing: c.ownCompany ? const Text('Công ty bạn', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)) : null,
  );

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final statusText = p == null ? null : connectPartnerMergeStatusText(p.status);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Gộp tài khoản khách', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            TextField(
              key: const Key('mergePhone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              onChanged: (_) => _edited(),
              decoration: const InputDecoration(labelText: 'Số điện thoại', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mergePassword'),
              controller: _password,
              obscureText: _hide,
              autofillHints: const [AutofillHints.password],
              onChanged: (_) => _edited(),
              onSubmitted: (_) => _check(),
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (p == null)
              FilledButton(
                key: const Key('mergeCheck'),
                onPressed: _filled && !_busy ? _check : null,
                child: Text(_busy ? 'Đang kiểm tra…' : 'Kiểm tra'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, key: const Key('mergeError'), style: const TextStyle(color: WebPalette.danger500, fontSize: 13)),
              ),
            if (p != null) ...[
              const SizedBox(height: 4),
              Text(
                [if (p.displayName.isNotEmpty) p.displayName, if (p.phoneMasked.isNotEmpty) p.phoneMasked].join(' · '),
                key: const Key('mergeAccount'),
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              if (statusText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(statusText, key: const Key('mergeStatus'), style: const TextStyle(fontSize: 13, color: WebPalette.danger500)),
                ),
              const SizedBox(height: 8),
              if (_conflicts.isNotEmpty) ...[for (final c in _conflicts) _company(c, conflict: true), const Divider(height: 16)],
              if (p.companies.isNotEmpty) const Text('Doanh nghiệp', style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500, fontWeight: FontWeight.w600)),
              for (final c in p.companies) _company(c),
              const SizedBox(height: 12),
              if (p.status == ConnectPartnerMergeStatus.ready || p.status == ConnectPartnerMergeStatus.already)
                FilledButton(
                  key: const Key('mergeConfirm'),
                  onPressed: _busy ? null : _merge,
                  child: Text(_busy ? 'Đang gộp…' : 'Gộp'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
