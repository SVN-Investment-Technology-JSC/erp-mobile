import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_biometric.dart';
import '../connect_customer_theme.dart';

/// "Hỗ trợ Face ID / vân tay lần sau" (mẫu màn 2): sau lần đăng nhập / tạo tài khoản đầu tiên trên máy, hỏi MỘT lần có bật mở khoá bằng sinh
/// trắc học không (máy không hỗ trợ thì không hỏi). "Để sau" nhớ theo tài khoản; bật/tắt lại ở Cài đặt › Phương thức đăng nhập (slice M1).
class ConnectBiometricOffer {
  ConnectBiometricOffer._();

  static String askedKey(String accountId) => 'connect_biometric_offer:$accountId';

  static bool _pending = false;

  /// Đăng nhập từ màn đăng nhập chung (màn đó bị thay bằng vỏ khách ngay): vỏ khách dựng kế tiếp sẽ gợi ý.
  static void offerOnNextShell() => _pending = true;
  static void cancelPending() => _pending = false;

  /// Vỏ khách gọi khi dựng: có hẹn thì gợi ý (một lần).
  static Future<void> showIfPending(BuildContext context) async {
    if (!_pending) return;
    _pending = false;
    await maybeShow(context);
  }

  static Future<void> maybeShow(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final account = auth.customerAccount;
    if (account == null || account.locked || account.biometric) return;
    final bio = ConnectAccountBiometric(auth: auth);
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(askedKey(account.accountId)) == true) return;
    } catch (_) {}
    final support = await bio.support();
    if (!support.available || !context.mounted) return;
    final face = support.kind == ConnectBiometricKind.face;
    final yes = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            key: const Key('biometricOffer'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: ConnectCustomerTheme.avatarBg, borderRadius: BorderRadius.circular(16)),
                  child: BrandSlotIcon.lucide(MobileIconSlots.connectBiometric, face ? LucideIcons.scanFace : LucideIcons.fingerprint, color: ConnectCustomerTheme.avatarText, size: 30),
                ),
              ),
              const SizedBox(height: 12),
              Text('connect.account.bio.offer_title'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ConnectCustomerTheme.text)),
              const SizedBox(height: 8),
              Text('connect.account.bio.offer_body'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, color: ConnectCustomerTheme.muted, height: 1.4)),
              const SizedBox(height: 18),
              FilledButton(key: const Key('biometricOfferYes'), style: ConnectCustomerTheme.primaryButton(height: 50), onPressed: () => Navigator.pop(ctx, true), child: Text('connect.account.bio.enable'.tr())),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('biometricOfferLater'),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: ConnectCustomerTheme.muted),
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('connect.account.bio.later'.tr()),
              ),
            ],
          ),
        ),
      ),
    );
    try {
      await prefs?.setBool(askedKey(account.accountId), true);
    } catch (_) {}
    if (yes != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await bio.enable(reason: 'connect.account.bio.reason'.tr());
    messenger?.showSnackBar(SnackBar(key: const Key('biometricOfferResult'), content: Text((ok ? 'connect.account.bio.enabled' : 'connect.account.bio.failed').tr())));
  }
}
