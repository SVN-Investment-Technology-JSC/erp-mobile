// Port spec web: moderation/pending-view.spec.tsx (pendingInitialTab) và hợp đồng SocialReportPage.
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/social/data/models/social_models.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_pending_screen.dart';

void main() {
  group('socialPendingInitialTab', () {
    test('kiểm duyệt viên mở đúng thẻ của đường dẫn', () {
      expect(socialPendingInitialTab('reports', true), 'reports');
      expect(socialPendingInitialTab('moderation', true), 'review');
      expect(socialPendingInitialTab('rejected', true), 'rejected');
      expect(socialPendingInitialTab(null, true), 'review');
    });

    test('người thường không mở được Cần duyệt / Báo cáo vi phạm', () {
      expect(socialPendingInitialTab('reports', false), 'pending');
      expect(socialPendingInitialTab('moderation', false), 'pending');
      expect(socialPendingInitialTab('rejected', false), 'rejected');
      expect(socialPendingInitialTab('mine', false), 'pending');
      expect(socialPendingInitialTab('la', false), 'pending');
    });
  });

  test('SocialPendingScreen.fromLink đọc tab và report', () {
    final screen = SocialPendingScreen.fromLink('/modules/social/pending?tab=reports&report=r-1');
    expect(screen.initialTab, 'reports');
    expect(screen.reportId, 'r-1');
    final rejected = SocialPendingScreen.fromLink('https://erp.example/modules/social/pending?tab=rejected');
    expect(rejected.initialTab, 'rejected');
    expect(rejected.reportId, isNull);
  });

  test('SocialReportPage.fromJson', () {
    final page = SocialReportPage.fromJson({
      'items': [
        {
          'id': 'r-1',
          'targetType': 'comment',
          'targetId': 'c-1',
          'status': 'resolved',
          'reason': 'Spam hoặc quảng cáo',
          'reporter': {'id': 'u1', 'name': 'An'},
          'createdAt': '2026-12-05T01:00:00Z',
          'target': {'label': 'Bình luận', 'postId': 'p-1', 'commentId': 'c-1'},
          'handledBy': {'id': 'u2', 'name': 'Bình'},
          'handleNote': 'Đã ẩn',
        },
      ],
      'openCount': 3,
      'nextCursor': 'abc',
    });
    expect(page.openCount, 3);
    expect(page.nextCursor, 'abc');
    final report = page.items.single;
    expect(report.targetTypeLabel, 'Bình luận');
    expect(report.targetPostId, 'p-1');
    expect(report.targetCommentId, 'c-1');
    expect(report.handledBy?.name, 'Bình');
    expect(SocialReport.statusLabel(report.status), 'Đã xử lý');
  });

  test('SocialPost đọc trạng thái, lý do từ chối, quyền duyệt', () {
    final post = SocialPost.fromJson({
      'id': 'p-1',
      'bodyHtml': '<p>x</p>',
      'status': 'rejected',
      'rejectReason': 'Thiếu nguồn',
      'capabilities': {'canModerate': true},
    });
    expect(post.status, 'rejected');
    expect(post.rejectReason, 'Thiếu nguồn');
    expect(post.canModerate, isTrue);
    expect(post.copyWith(pinned: true).status, 'rejected');
  });
}
