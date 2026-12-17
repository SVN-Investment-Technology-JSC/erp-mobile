import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/shared/widgets/comment_thread_view.dart';

void main() {
  final created = DateTime(2026, 12, 10, 10, 0);

  Widget host({
    required List<CommentThreadEntry> entries,
    Future<bool> Function(String id, String body)? onEdit,
    bool closed = false,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommentThreadView(
              title: 'Trao đổi',
              loading: false,
              entries: entries,
              loadingText: '...',
              emptyText: 'Trống',
              hintText: 'Viết...',
              closed: closed,
              closedNote: 'Đơn đã huỷ',
              searchMentions: (_) async => const [],
              onSend: (_, _) async => true,
              onEdit: onEdit,
            ),
          ),
        ),
      );

  CommentThreadEntry entry(String id, {bool canEdit = false, bool edited = false, String body = 'Ghi nhầm'}) => CommentThreadEntry(
        id: id,
        authorUserId: 'u-$id',
        authorName: 'Người $id',
        createdAt: created,
        body: body,
        mine: canEdit,
        canEdit: canEdit,
        edited: edited,
      );

  testWidgets('chỉ tin của mình có nút sửa; sửa xong gọi onEdit với nội dung mới', (tester) async {
    final calls = <(String, String)>[];
    await tester.pumpWidget(host(
      entries: [entry('a', canEdit: true), entry('b')],
      onEdit: (id, body) async {
        calls.add((id, body));
        return true;
      },
    ));
    expect(find.byKey(const Key('commentEdit-a')), findsOneWidget);
    expect(find.byKey(const Key('commentEdit-b')), findsNothing);

    await tester.tap(find.byKey(const Key('commentEdit-a')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('commentEditField')), 'Đã sửa lại');
    await tester.tap(find.byKey(const Key('commentEditSave')));
    await tester.pumpAndSettle();
    expect(calls, [('a', 'Đã sửa lại')]);
    expect(find.byKey(const Key('commentEditField')), findsNothing);
  });

  testWidgets('lưu thất bại thì giữ ô sửa để người dùng thử lại; huỷ thì đóng', (tester) async {
    await tester.pumpWidget(host(entries: [entry('a', canEdit: true)], onEdit: (_, _) async => false));
    await tester.tap(find.byKey(const Key('commentEdit-a')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('commentEditField')), 'x');
    await tester.tap(find.byKey(const Key('commentEditSave')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('commentEditField')), findsOneWidget);
    await tester.tap(find.byKey(const Key('commentEditCancel')));
    await tester.pump();
    expect(find.byKey(const Key('commentEditField')), findsNothing);
  });

  testWidgets('hiện nhãn "đã sửa"; không có onEdit thì không có nút; luồng đóng vẫn sửa được', (tester) async {
    await tester.pumpWidget(host(entries: [entry('a', canEdit: true, edited: true)], onEdit: null));
    expect(find.text('đã sửa'), findsOneWidget);
    expect(find.byKey(const Key('commentEdit-a')), findsNothing);

    await tester.pumpWidget(host(entries: [entry('a', canEdit: true)], onEdit: (_, _) async => true, closed: true));
    expect(find.text('Đơn đã huỷ'), findsOneWidget);
    expect(find.byKey(const Key('commentEdit-a')), findsOneWidget);
  });
}
