import 'package:flutter/widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../data/models/social_models.dart';
import '../data/services/social_service.dart';

/// Bấm tên / ảnh tác giả của bài (Nhật ký: mở trang cá nhân).
typedef SocialAuthorTap = void Function(BuildContext context, SocialUserRef author);

/// "Chia sẻ" ở menu bài (Nhật ký: chia sẻ bài vào một chat).
typedef SocialShareTap = void Function(BuildContext context, SocialPost post);

/// Màu nhấn của các màn Mạng nội bộ: [fill] nền nút chính (Đăng, gửi bình luận) với chữ [onFill]; [text] chữ / icon nhấn trên nền trắng
/// (Trả lời, nhắc tên, đã Thích); [soft] / [onSoft] ô chọn đang bật (người xem). Mặc định màu của Mạng nội bộ; Nhật ký của khách truyền màu
/// chủ đạo của vỏ khách / doanh nghiệp.
class SocialAccent {
  const SocialAccent({required this.fill, required this.onFill, required this.text, required this.soft, required this.onSoft});

  final Color fill;
  final Color onFill;
  final Color text;
  final Color soft;
  final Color onSoft;

  static const SocialAccent erp = SocialAccent(
    fill: WebPalette.info500,
    onFill: Color(0xFFFFFFFF),
    text: WebPalette.info500,
    soft: WebPalette.neutral100Xeff6ff,
    onSoft: WebPalette.info500,
  );
}

/// [SocialService] của nhánh cây: mặc định Mạng nội bộ của nhân viên (Dio ERP); Nhật ký của khách ERP Connect bọc [SocialScope] với
/// `PersonalSpaceController.social` để CÙNG màn (thẻ bài, bình luận, soạn bài, trang bài) gọi `personal/social/*`.
/// Bảng dưới / màn đẩy lên Navigator không thừa kế scope: bọc lại bằng [SocialScope.wrap].
class SocialScope extends InheritedWidget {
  const SocialScope({
    super.key,
    required this.service,
    this.accent = SocialAccent.erp,
    this.slots = const {},
    this.personalTitle,
    this.onAuthorTap,
    this.onShare,
    required super.child,
  });

  /// Bấm tên / ảnh tác giả ở thẻ bài; null = không bấm được.
  final SocialAuthorTap? onAuthorTap;

  /// Mục "Chia sẻ" ở menu bài; null = không có mục.
  final SocialShareTap? onShare;

  /// Hàm bấm tác giả của nhánh (xem [onAuthorTap]).
  static SocialAuthorTap? authorTapOf(BuildContext context) => context.getInheritedWidgetOfExactType<SocialScope>()?.onAuthorTap;

  /// Hàm "Chia sẻ" của nhánh (xem [onShare]).
  static SocialShareTap? shareOf(BuildContext context) => context.getInheritedWidgetOfExactType<SocialScope>()?.onShare;

  final SocialService service;

  /// Màu nhấn của nhánh (Nhật ký của khách: màu chủ đạo của vỏ khách).
  final SocialAccent accent;

  /// Vị trí icon của nhánh theo khoá [SocialSlot] (Nhật ký của khách: `connect.portal.feed.*`); vắng = icon Lucide như cũ.
  final Map<String, String> slots;

  /// Tên mục ở tiêu đề ô soạn của vùng Cá nhân: "<tên> · Bạn bè" / "<tên> · Chỉ mình tôi" (Nhật ký của nhân viên: "Nhật ký cá nhân"); null = "Tạo bài viết".
  final String? personalTitle;

  /// Tên mục của ô soạn vùng Cá nhân trong nhánh (xem [personalTitle]).
  static String? personalTitleOf(BuildContext context) => context.getInheritedWidgetOfExactType<SocialScope>()?.personalTitle;

  /// Vị trí icon của [key] ([SocialSlot]) trong nhánh; null = không có (vẽ icon Lucide).
  static String? slotOf(BuildContext context, String key) => context.getInheritedWidgetOfExactType<SocialScope>()?.slots[key];

  /// Màu nhấn của nhánh; ngoài scope là màu Mạng nội bộ.
  static SocialAccent accentOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SocialScope>()?.accent ?? SocialAccent.erp;

  /// Dịch vụ của nhánh (đăng ký phụ thuộc, dùng trong `build`).
  static SocialService of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SocialScope>()?.service ?? SocialService();

  /// Dịch vụ của nhánh, không đăng ký phụ thuộc (dùng trong hàm bấm / sau `await`).
  static SocialService read(BuildContext context) => context.getInheritedWidgetOfExactType<SocialScope>()?.service ?? SocialService();

  /// Vùng Cá nhân (Nhật ký của khách): ẩn chuyên mục, nhóm, ghim, báo cáo, hẹn giờ…; quyền xem "Bạn bè" / "Chỉ mình tôi".
  static bool personalOf(BuildContext context) => read(context).personal;

  /// Bọc [child] (bảng dưới, màn mới) bằng scope của [context]; ngoài scope trả nguyên [child].
  static Widget wrap(BuildContext context, Widget child) {
    final s = context.getInheritedWidgetOfExactType<SocialScope>();
    return s == null
        ? child
        : SocialScope(service: s.service, accent: s.accent, slots: s.slots, personalTitle: s.personalTitle, onAuthorTap: s.onAuthorTap, onShare: s.onShare, child: child);
  }

  @override
  bool updateShouldNotify(SocialScope oldWidget) => !identical(oldWidget.service, service) || !identical(oldWidget.accent, accent);
}

/// Khoá của [SocialScope.slots]: nút dưới bài ([like], [comment], [bookmark]), menu bài / bình luận ([more]), gửi bình luận ([send]), ô soạn
/// ([compose], [image], [video], [remove] gỡ tệp, người xem [audienceFriends] / [audiencePrivate]), bài đã lưu ([saved]), chia sẻ bài ([share]).
abstract final class SocialSlot {
  static const like = 'like';
  static const comment = 'comment';
  static const bookmark = 'bookmark';
  static const more = 'more';
  static const send = 'send';
  static const compose = 'compose';
  static const image = 'image';
  static const video = 'video';
  static const remove = 'remove';
  static const audienceFriends = 'audienceFriends';
  static const audiencePrivate = 'audiencePrivate';
  static const saved = 'saved';
  static const share = 'share';
}
