# Cá nhân hoá (cỡ chữ, font chữ)

Mỗi người tự chọn cỡ chữ và font chữ cho cả app. Đổi là áp dụng ngay, không cần khởi động lại.

## Vào màn
- Tab **Phân hệ**, mục **TIỆN ÍCH**, **Cá nhân hoá** (tìm nhanh bằng chữ "cá nhân").
- Tab **Tài khoản**, thẻ **Cá nhân hoá**.
- **Tài khoản của tôi**, thẻ **Cá nhân hoá**.

## Giá trị
- Cỡ chữ 5 mức: Nhỏ 0.9, **Vừa 1.0 (mặc định)**, Lớn 1.15, Rất lớn 1.3, Cực lớn 1.5. Nhân với cỡ chữ hệ điều hành, kết quả giới hạn 0.8 đến 1.6 (`TextSizeLevel`, `lib/core/theme/personalization.dart`).
- Font: Mặc định (font hệ thống, như trước), Be Vietnam Pro, Inter, Noto Serif (có chân). Ba font sau đóng gói sẵn trong `assets/fonts` (giấy phép OFL, đã tách Latin và tiếng Việt, đủ dấu, chạy khi không có mạng, khoảng 1.3 MB). Nét đậm 600 chọn nét 600 hoặc 700 gần nhất.

## Cách hoạt động
- `PersonalizationController` (singleton, `Provider`) giữ cài đặt, `main.dart` nghe và dựng lại theme.
- Cỡ chữ: `PersonalTextScale` bọc `MaterialApp.builder` (`MediaQuery.textScaler`), phủ cả hộp thoại và bottom sheet.
- Font: `buildAppTheme(font:)` trong `lib/core/theme/app_theme.dart` đặt `ThemeData.fontFamily`. Không đặt font riêng từng màn. Chữ đơn cách (`monospace`) và font riêng của khối chào Trang chủ giữ nguyên.
- Lưu cục bộ bằng `SharedPreferences`, khoá `personalization.v1.<userId>`, nên giữ khi đăng xuất rồi đăng nhập lại cùng tài khoản và không lẫn giữa các tài khoản trên một máy. Khoá `personalization.last_user` để màn đăng nhập dùng lại cài đặt của người dùng gần nhất. Chưa đồng bộ lên máy chủ (API tuỳ chọn chung chưa có).

## Viết bố cục cho chữ to
- Ô có chiều cao cố định chứa chữ: dùng `scaledExtent(context, N)` (`lib/core/theme/text_scale.dart`), bằng N ở cỡ thường.
- Lưới thẻ có chữ: `childAspectRatio: scaledAspectRatio(context, X)` hoặc `mainAxisExtent`.
- Thanh dưới của Trang chủ giới hạn chữ tối đa 1.15 và tự co vừa ô.
- Dò tràn bố cục: `TS=1.6 flutter test` chạy mọi widget test với chữ 1.6x trên màn 360x780 (`test/flutter_test_config.dart`); lỗi `RenderFlex overflowed` là chỗ vỡ. Dòng có chữ trong `Row` thì bọc `Expanded`/`Flexible` hoặc dùng `Wrap`.
