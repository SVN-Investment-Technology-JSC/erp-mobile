import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';

void main() {
  group('chatSignalNeedsRefresh', () {
    test('chính mình đọc ở thiết bị khác (web, trợ lý): tải lại để số chưa đọc đồng bộ', () {
      expect(chatSignalNeedsRefresh('read', 'ABC', 'abc'), isTrue);
    });

    test('người khác đọc, hay chưa biết mình là ai: không tải lại', () {
      expect(chatSignalNeedsRefresh('read', 'xyz', 'abc'), isFalse);
      expect(chatSignalNeedsRefresh('read', 'abc', null), isFalse);
      expect(chatSignalNeedsRefresh('read', null, 'abc'), isFalse);
    });

    test('đã nhận thì không; tin mới, sửa, tuỳ chọn thì có', () {
      expect(chatSignalNeedsRefresh('delivered', 'abc', 'abc'), isFalse);
      expect(chatSignalNeedsRefresh('message.created', 'xyz', 'abc'), isTrue);
      expect(chatSignalNeedsRefresh('prefs.changed', 'abc', 'abc'), isTrue);
    });
  });
}
