// Đồng bộ Mạng nội bộ với web: báo cáo vi phạm, gửi lại bài bị từ chối, nhóm, sinh nhật, tìm kiếm.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/social/data/models/social_extra_models.dart';
import 'package:power_quality_analysis/features/social/data/models/social_models.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_group_screen.dart';
import 'package:power_quality_analysis/features/social/presentation/widgets/sheets/social_create_post_sheet.dart';
import 'package:power_quality_analysis/features/social/presentation/widgets/sheets/social_report_dialog.dart';

SocialPost _rejectedPost({String html = '<p>Nội dung cũ</p>'}) => SocialPost.fromJson({
      'id': 'p1',
      'author': {'id': 'u1', 'name': 'An'},
      'kind': 'post',
      'title': 'Tiêu đề cũ',
      'bodyHtml': html,
      'status': 'rejected',
      'rejectReason': 'Thiếu thông tin',
      'publishedAt': '2026-12-05T01:00:00Z',
      'capabilities': {'canEdit': true, 'canDelete': true, 'canPin': false, 'canComment': true},
    });

void main() {
  group('lý do báo cáo', () {
    test('ghép lý do gợi ý và ghi chú', () {
      expect(socialComposeReportReason('Spam hoặc quảng cáo', ''), 'Spam hoặc quảng cáo');
      expect(socialComposeReportReason(null, '  Có link lạ  '), 'Có link lạ');
      expect(socialComposeReportReason('Spam hoặc quảng cáo', 'Link lạ'), 'Spam hoặc quảng cáo: Link lạ');
    });

    test('kiểm tra độ dài như web (5..500)', () {
      expect(socialReportReasonError(''), isNotNull);
      expect(socialReportReasonError('abcd'), isNotNull);
      expect(socialReportReasonError('abcde'), isNull);
      expect(socialReportReasonError('a' * 501), isNotNull);
    });
  });

  group('HTML bài viết', () {
    test('chữ thuần <-> HTML an toàn', () {
      expect(socialPlainToHtml('a < b & c\nd\n\ne'), '<p>a &lt; b &amp; c<br>d</p><p>e</p>');
      expect(socialHtmlToPlain('<p>Một</p><p>Hai<br>ba &amp; bốn</p>'), 'Một\n\nHai\nba & bốn');
    });
  });

  group('mô hình', () {
    test('SocialPost đọc canReport, nhóm, giờ hẹn', () {
      final post = SocialPost.fromJson({
        'id': 'p2',
        'author': {'id': 'u2', 'name': 'Bình'},
        'bodyHtml': '<p>x</p>',
        'status': 'scheduled',
        'scheduledAt': '2026-12-10T02:00:00Z',
        'group': {'id': 'g1', 'name': 'Kỹ thuật'},
        'publishedAt': '2026-12-05T01:00:00Z',
        'capabilities': {'canReport': true, 'canPublishNow': true},
      });
      expect(post.canReport, isTrue);
      expect(post.canPublishNow, isTrue);
      expect(post.groupId, 'g1');
      expect(post.groupName, 'Kỹ thuật');
      expect(post.scheduledAt, isNotNull);
      expect(_rejectedPost().canReport, isFalse);
    });

    test('SocialGroupSummary đọc myMembership của máy chủ', () {
      final group = SocialGroupSummary.fromJson({
        'id': 'g1',
        'name': 'Kỹ thuật',
        'privacy': 'private',
        'memberCount': 4,
        'myMembership': {'role': 'admin', 'joinedAt': '2026-12-01T00:00:00Z'},
      });
      expect(group.isMember, isTrue);
      expect(group.role, 'admin');
      final pending = SocialGroupSummary.fromJson({'id': 'g2', 'name': 'B', 'myJoinRequestId': 'r1'});
      expect(pending.isMember, isFalse);
      expect(pending.myJoinRequestId, 'r1');
    });

    test('SocialGroupDetail và các mục của trang nhóm theo quyền', () {
      final manager = SocialGroupDetail.fromJson({
        'id': 'g1',
        'name': 'Kỹ thuật',
        'privacy': 'public',
        'access': 'full',
        'memberCount': 4,
        'pendingJoinRequestCount': 2,
        'myMembership': {'role': 'admin'},
        'capabilities': {'canManage': true, 'canPost': true, 'canLeave': true},
      });
      expect(socialGroupTabsFor(manager), ['feed', 'announcements', 'members', 'requests', 'reports']);
      final member = SocialGroupDetail.fromJson({
        'id': 'g1',
        'name': 'Kỹ thuật',
        'access': 'full',
        'myMembership': {'role': 'member'},
        'capabilities': {'canPost': true},
      });
      expect(socialGroupTabsFor(member), ['feed', 'announcements', 'members']);
      final preview = SocialGroupDetail.fromJson({
        'id': 'g3',
        'name': 'Riêng tư',
        'privacy': 'private',
        'access': 'preview',
        'capabilities': {'canRequestJoin': true},
      });
      expect(preview.isFull, isFalse);
      expect(socialGroupTabsFor(preview), isEmpty);
    });

    test('SocialBirthdaysUpcoming', () {
      final data = SocialBirthdaysUpcoming.fromJson({
        'today': '2026-12-05',
        'total': 2,
        'groups': [
          {
            'year': 2026,
            'month': 12,
            'items': [
              {
                'user': {'id': 'u1', 'name': 'An', 'unitName': 'Kỹ thuật'},
                'birthday': {'day': 5, 'month': 12},
                'date': '2026-12-05',
                'daysUntil': 0,
                'isToday': true,
                'age': 30,
              },
              {
                'user': {'id': 'u2', 'name': 'Bình'},
                'birthday': {'day': 6, 'month': 12},
                'date': '2026-12-06',
                'daysUntil': 1,
                'isToday': false,
              },
            ],
          },
        ],
      });
      final items = data.groups.single.items;
      expect(socialBirthdayWhen(items[0]), 'Hôm nay');
      expect(socialBirthdayWhen(items[1]), 'Ngày mai');
      expect(items[0].age, 30);
      expect(items[1].age, isNull);
    });

    test('truy vấn tìm kiếm cần tối thiểu 2 ký tự', () {
      expect(socialNormalizeSearchQuery(' a '), '');
      expect(socialNormalizeSearchQuery('  kế   hoạch '), 'kế hoạch');
      expect(socialNormalizeSearchQuery('x' * 150).length, socialSearchQueryMax);
    });
  });

  group('liên kết nhóm', () {
    test('fromLink đọc nhóm, mục và báo cáo', () {
      final screen = SocialGroupScreen.fromLink('/modules/social/groups/g-1/reports?report=r-9')!;
      expect(screen.groupId, 'g-1');
      expect(screen.initialSection, 'reports');
      expect(screen.reportId, 'r-9');
      final plain = SocialGroupScreen.fromLink('https://erp.example/groups/g-2')!;
      expect(plain.groupId, 'g-2');
      expect(plain.initialSection, 'feed');
      expect(plain.reportId, isNull);
      expect(SocialGroupScreen.fromLink('/modules/social/pending'), isNull);
      expect(socialParseGroupSection('la'), 'feed');
    });
  });

  group('giao diện', () {
    testWidgets('Sửa và gửi lại: nạp nội dung cũ và lý do từ chối', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SocialCreatePostSheet(topics: const [], editing: _rejectedPost())),
      ));
      expect(find.text('Sửa và gửi lại'), findsOneWidget);
      expect(find.text('Gửi lại để duyệt'), findsOneWidget);
      expect(find.textContaining('Lý do từ chối: Thiếu thông tin'), findsOneWidget);
      expect(find.text('Nội dung cũ'), findsOneWidget);
      expect(find.text('Tiêu đề cũ'), findsOneWidget);
      // Sửa bài không đổi loại bài.
      expect(find.text('Thông báo'), findsNothing);
    });

    testWidgets('bài có định dạng được cảnh báo khi sửa', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SocialCreatePostSheet(topics: const [], editing: _rejectedPost(html: '<p><strong>Đậm</strong></p>'))),
      ));
      expect(find.textContaining('định dạng'), findsOneWidget);
    });

    testWidgets('hộp báo cáo kiểm tra lý do trước khi gửi', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSocialReportDialog(context, targetType: 'post', targetId: 'p1'),
            child: const Text('mở'),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      expect(find.text('Báo cáo bài viết'), findsOneWidget);
      expect(find.text('Spam hoặc quảng cáo'), findsOneWidget);
      await tester.tap(find.text('Gửi báo cáo'));
      await tester.pump();
      expect(find.text('Hãy chọn hoặc nhập lý do báo cáo.'), findsOneWidget);
    });
  });
}

