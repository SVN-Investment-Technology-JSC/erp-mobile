import 'cx_date_wheel.dart';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/avatar_image.dart';
import '../../../../shared/widgets/avatar_crop_screen.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/account/connect_settings_api.dart';
import '../../domain/connect_account_models.dart';
import '../../domain/connect_phone.dart';
import '../customer/cx_theme.dart';
import 'customer_settings_tab.dart';
import 'cx_page.dart';

/// Nguồn ảnh khi đổi ảnh đại diện (test thay được).
typedef CxPhotoSource = Future<Uint8List?> Function(BuildContext context, {required bool camera});

/// Màn 9 "‹ Hồ sơ cá nhân  Lưu": ảnh tròn 90 + "📷 Đổi ảnh đại diện" (Chụp ảnh · Chọn từ thư viện · Xoá ảnh, JPG/PNG ≤ 5MB, cắt tròn),
/// Tên hiển thị, Chức danh, Số điện thoại (đổi số cần mật khẩu), "Email & công ty do ERP quản lý, liên hệ admin để đổi."
/// Khách vãng lai: chỉ đổi tên trong doanh nghiệp (`PATCH me`), ảnh/chức danh/số bị khoá kèm lời nhắc tạo tài khoản.
class CustomerProfilePage extends StatefulWidget {
  const CustomerProfilePage({super.key});

  /// Chọn ảnh (mặc định: camera qua image_picker, thư viện qua file_picker). Test gán bản giả.
  static CxPhotoSource pickPhoto = _defaultPick;

  /// Cắt tròn trên máy rồi nén JPEG vuông 512px (như ảnh nhân viên). Test gán bản giả.
  static Future<Uint8List?> Function(BuildContext context, Uint8List source) cropPhoto = _defaultCrop;

  static Future<Uint8List?> _defaultPick(BuildContext context, {required bool camera}) async {
    if (camera) {
      final shot = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 90, preferredCameraDevice: CameraDevice.front);
      return shot == null ? null : await shot.readAsBytes();
    }
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['jpg', 'jpeg', 'png']);
    if (files.isEmpty) return null;
    return files.first.readAsBytes();
  }

  static Future<Uint8List?> _defaultCrop(BuildContext context, Uint8List source) async {
    final rect = await showAvatarCropScreen(context, source);
    if (rect == null) return null;
    return prepareAvatarImage(source, crop: rect);
  }

  @override
  State<CustomerProfilePage> createState() => _CustomerProfilePageState();
}

class _CustomerProfilePageState extends State<CustomerProfilePage> {
  final _name = TextEditingController();
  final _job = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _fullName = TextEditingController();

  /// Ngày sinh `YYYY-MM-DD` (chỉ mình thấy đủ; bạn bè thấy theo Quyền riêng tư › Ngày sinh).
  String? _birth;
  bool _busy = false;
  String? _error;
  String? _ok;
  String? _avatar;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = CustomerSettingsScope.of(context);
    final a = s.account?.account;
    _name.text = s.displayName;
    _job.text = a?.jobTitle ?? '';
    _phone.text = connectDisplayPhone(a?.phone);
    _avatar = a?.avatarUrl;
    _fullName.text = a?.fullName ?? '';
    _birth = a?.dateOfBirth;
    _phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _job.dispose();
    _phone.dispose();
    _password.dispose();
    _fullName.dispose();
    super.dispose();
  }

  bool get _phoneChanged {
    final a = CustomerSettingsScope.of(context).account?.account;
    if (a == null) return false;
    String digits(String v) => v.replaceAll(RegExp(r'\D'), '');
    return digits(_phone.text) != digits(connectDisplayPhone(a.phone));
  }

  void _status({String? error, String? ok}) => setState(() {
    _error = error;
    _ok = ok;
  });

  Future<void> _photoMenu() async {
    final s = CustomerSettingsScope.of(context);
    if (s.account == null || _busy) return;
    final r = await changeCustomerAvatar(context, hasAvatar: (_avatar ?? '').isNotEmpty, onBusy: (v) {
      if (mounted) setState(() => _busy = v);
    });
    if (!mounted || r == null) return;
    if (r.error != null) return _status(error: r.error);
    _avatar = r.url;
    await s.onAccountChanged();
    _status(ok: 'connect.account.settings.saved'.tr());
  }

  Future<void> _save() async {
    final s = CustomerSettingsScope.of(context);
    final clean = _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return _status(error: 'connect.account.profile.name_required'.tr());
    final api = ConnectSettingsApis.current;
    final changePhone = _phoneChanged;
    if (changePhone && _password.text.isEmpty) return _status(error: 'connect.account.profile.phone_password_required'.tr());
    setState(() {
      _busy = true;
      _error = null;
      _ok = null;
    });
    try {
      if (s.account != null) {
        final job = _job.text.trim();
        final a = s.account!.account;
        final full = _fullName.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        await api.updateProfile(
          displayName: clean,
          jobTitle: job.isEmpty ? null : job,
          clearJobTitle: job.isEmpty,
          fullName: full.isNotEmpty && full != (a.fullName ?? '') ? full : null,
          dateOfBirth: _birth != null && _birth != a.dateOfBirth ? _birth : null,
        );
        if (changePhone) {
          final raw = _phone.text.replaceAll(RegExp(r'\s+'), '');
          await api.changePhone(phone: connectPhoneE164(raw) ?? raw, password: _password.text);
          _password.clear();
        }
        await s.onAccountChanged();
      } else if (s.session != null) {
        final session = s.session!;
        final saved = await api.updateCompanyName(session, clean);
        if (!mounted) return;
        final auth = context.read<AuthProvider>();
        await auth.addWalletSession(session.copyWith(displayName: saved), activate: auth.customerSession?.tenantCode == session.tenantCode);
      }
      _status(ok: 'connect.account.settings.saved'.tr());
    } catch (e) {
      _status(error: cxErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = CustomerSettingsScope.of(context);
    final account = s.account;
    Widget label(String text) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 4, left: 2), child: Text(text, style: const TextStyle(fontSize: 13.5, color: Cx.text)));
    return CxPage(
      title: 'connect.account.profile.title'.tr(),
      listKey: const Key('cxProfile'),
      actions: [CxBarButton('connect.account.settings.save'.tr(), key: const Key('cxProfileSave'), onPressed: _busy ? null : _save)],
      children: [
        const SizedBox(height: 10),
        Center(
          child: CxAvatar(key: const Key('cxProfileAvatar'), seed: account?.account.id ?? s.session?.accountId ?? '', name: _name.text.isEmpty ? s.displayName : _name.text, imageUrl: _avatar, size: 90),
        ),
        const SizedBox(height: 10),
        Center(
          child: SizedBox(
            width: 220,
            child: CxButton('connect.account.profile.change_photo'.tr(), key: const Key('cxChangePhoto'), outline: true, busy: _busy, onPressed: account == null ? null : _photoMenu),
          ),
        ),
        label('connect.account.profile.name'.tr()),
        TextField(key: const Key('cxProfileName'), controller: _name, maxLength: 80, decoration: cxInput().copyWith(counterText: ''), textCapitalization: TextCapitalization.words),
        if (account != null) ...[
          label('Họ tên'),
          TextField(key: const Key('cxProfileFullName'), controller: _fullName, maxLength: 80, decoration: cxInput().copyWith(counterText: ''), textCapitalization: TextCapitalization.words),
          label('Ngày sinh'),
          InkWell(
            key: const Key('cxProfileBirthday'),
            borderRadius: BorderRadius.circular(8),
            onTap: _busy
                ? null
                : () async {
                    final v = await showCxDateWheel(context, initial: _birth);
                    if (v != null && mounted) setState(() => _birth = v);
                  },
            child: InputDecorator(
              decoration: cxInput(hint: 'Chọn ngày sinh'),
              isEmpty: (_birth ?? '').isEmpty,
              child: Text(cxDateLabel(_birth), style: const TextStyle(fontSize: 14.5, color: Cx.text)),
            ),
          ),
        ],
        label('connect.account.profile.job_title'.tr()),
        TextField(key: const Key('cxProfileJob'), controller: _job, maxLength: 80, enabled: account != null, decoration: cxInput().copyWith(counterText: '')),
        label('connect.account.profile.phone'.tr()),
        TextField(key: const Key('cxProfilePhone'), controller: _phone, enabled: account != null, keyboardType: TextInputType.phone, decoration: cxInput()),
        if (_phoneChanged) ...[
          label('connect.account.profile.phone_password'.tr()),
          TextField(key: const Key('cxProfilePhonePassword'), controller: _password, obscureText: true, decoration: cxInput()),
        ],
        CxStatus(error: _error, ok: _ok),
      ],
    );
  }
}

/// Đổi ảnh đại diện tài khoản khách (Cài đặt › ảnh ở đầu trang, Hồ sơ cá nhân): Chụp ảnh · Chọn từ thư viện · Xoá ảnh; JPG/PNG ≤ 5MB, cắt tròn,
/// tải lên `account/me/avatar`. Trả null khi bỏ; `url` = ảnh mới (null khi xoá); `error` = câu lỗi ngắn.
Future<({String? url, String? error})?> changeCustomerAvatar(BuildContext context, {required bool hasAvatar, void Function(bool busy)? onBusy}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Cx.surface,
    builder: (ctx) => cxThemed(
      ctx,
      SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(key: const Key('cxPhotoCamera'), minTileHeight: 52, leading: const Icon(LucideIcons.camera, color: Cx.n600), title: Text('connect.account.profile.take_photo'.tr()), onTap: () => Navigator.pop(ctx, 'camera')),
            ListTile(key: const Key('cxPhotoLibrary'), minTileHeight: 52, leading: const Icon(LucideIcons.image, color: Cx.n600), title: Text('connect.account.profile.pick_photo'.tr()), onTap: () => Navigator.pop(ctx, 'library')),
            if (hasAvatar)
              ListTile(
                key: const Key('cxPhotoRemove'),
                minTileHeight: 52,
                leading: const Icon(LucideIcons.trash2, color: Cx.danger),
                title: Text('connect.account.profile.remove_photo'.tr(), style: const TextStyle(color: Cx.danger)),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || choice == null) return null;
  if (choice == 'remove') {
    onBusy?.call(true);
    try {
      await ConnectSettingsApis.current.removeAvatar();
      return (url: null, error: null);
    } catch (e) {
      return (url: null, error: cxErrorText(e));
    } finally {
      onBusy?.call(false);
    }
  }
  final bytes = await CustomerProfilePage.pickPhoto(context, camera: choice == 'camera');
  if (!context.mounted || bytes == null || bytes.isEmpty) return null;
  if (bytes.length > kAvatarMaxSourceBytes) return (url: null, error: 'connect.account.profile.too_big'.tr());
  if (!_isJpegOrPng(bytes)) return (url: null, error: 'connect.account.profile.bad_type'.tr());
  Uint8List? jpeg;
  try {
    jpeg = await CustomerProfilePage.cropPhoto(context, bytes);
  } on AvatarImageException {
    return (url: null, error: 'connect.account.profile.bad_type'.tr());
  }
  if (!context.mounted || jpeg == null) return null;
  onBusy?.call(true);
  try {
    final url = await ConnectSettingsApis.current.uploadAvatar(jpeg);
    return (url: url, error: null);
  } catch (e) {
    return (url: null, error: cxErrorText(e));
  } finally {
    onBusy?.call(false);
  }
}

bool _isJpegOrPng(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return true;
  return b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
}
