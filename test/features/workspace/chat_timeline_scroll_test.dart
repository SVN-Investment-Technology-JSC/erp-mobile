import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:provider/provider.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_api_base.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_timeline_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/chats/chat_timeline_pane.dart';

/// Trao đổi dự án (Workspace, cột "Trao đổi chung" của `ChatTimelinePane`, danh sách đảo chiều): tin mới tới khi đang ở cuối thì tin mới hiện đủ;
/// đang cuộn lên đọc tin cũ thì giữ nguyên chỗ đang đọc (không giật); bàn phím mở vẫn thấy tin cuối.

ChatTimelineEntry _entry(int i) {
  final at = DateTime.utc(2026, 12, 29, 8).add(Duration(minutes: i)).toIso8601String();
  return ChatTimelineEntry.fromJson({
    'entityType': 'project',
    'entityId': 'p1',
    'message': {'id': 'w$i', 'body': 'Trao đổi số $i: nội dung đủ dài để chiếm một dòng trong cột trao đổi chung', 'createdBy': i.isEven ? 'u2' : 'me', 'createdAt': at, 'updatedAt': at},
  });
}

class _Api extends WorkspaceChatTimelineApi {
  List<ChatTimelineEntry> entries = [for (var i = 0; i < 45; i++) _entry(i)];

  @override
  Future<WorkspaceApiResult<ChatTimelinePage>> loadTimeline(String projectId, {String? before, ChatTimelineFilter filter = const ChatTimelineFilter()}) async =>
      WorkspaceApiResult.success(ChatTimelinePage(items: List.of(entries)));

  @override
  Future<WorkspaceApiResult<List<WorkspaceDocumentItem>>> loadDocuments(String projectId) async => const WorkspaceApiResult.success(<WorkspaceDocumentItem>[]);

  @override
  Future<WorkspaceApiResult<List<WorkspaceFolderItem>>> loadFolders(String projectId) async => const WorkspaceApiResult.success(<WorkspaceFolderItem>[]);
}

class _Auth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
}

class _Chat extends ChatProvider {
  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
}

class _Signals {
  void Function(Map<String, dynamic> data)? onData;
  VoidCallback listen(String event, void Function(Map<String, dynamic> data) handler, {VoidCallback? onReconnected}) {
    onData = handler;
    return () => onData = null;
  }
}

Future<(_Api, _Signals)> _open(WidgetTester tester, {double width = 390, double scale = 1.0}) async {
  tester.view.physicalSize = Size(width, 760);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final api = _Api();
  final signals = _Signals();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: _Auth()),
      ChangeNotifierProvider<ChatProvider>.value(value: _Chat()),
    ],
    child: MaterialApp(
    home: Scaffold(
      body: ChatTimelinePane(
        projectId: 'p1',
        items: const [],
        members: const [],
        nameOf: (id) => id == 'me' ? 'Tôi' : 'Lan',
        canReply: true,
        canUpload: false,
        controlledColumn: 1,
        showFilterBar: false,
        api: api,
        realtimeListen: signals.listen,
      ),
    ),
  )));
  await _settle(tester);
  return (api, signals);
}

Future<void> _settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Cột đang hiện (IndexedStack): danh sách đảo chiều, 0 = cuối (tin mới nhất).
ScrollPosition _pos(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.descendant(of: find.byType(ChatTimelinePane), matching: find.byType(Scrollable)))
    .where((s) => s.widget.axisDirection == AxisDirection.up && s.context.findRenderObject()?.paintBounds.isEmpty == false)
    .where((s) => TickerMode.valuesOf(s.context).enabled)
    .first
    .position;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  for (final width in [320.0, 480.0]) {
    testWidgets('đang ở cuối, tin mới tới → tin mới hiện đủ; bàn phím mở → vẫn ở cuối (rộng $width, chữ x1.5)', (tester) async {
      final (api, signals) = await _open(tester, width: width, scale: 1.5);
      expect(_pos(tester).pixels, 0, reason: 'mở cột: ở cuối');
      api.entries = [...api.entries, _entry(45)];
      signals.onData!({'projectId': 'p1', 'change': 'message'});
      await _settle(tester);
      expect(find.textContaining('Trao đổi số 45'), findsOneWidget);
      expect(_pos(tester).pixels, 0, reason: 'tin mới hiện đủ ở cuối');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await _settle(tester);
      expect(_pos(tester).pixels, 0, reason: 'bàn phím mở: vẫn ở cuối');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('đang cuộn lên đọc tin cũ → giữ nguyên chỗ đang đọc khi có tin mới (không giật)', (tester) async {
    final (api, signals) = await _open(tester);
    final p = _pos(tester);
    p.jumpTo(600);
    await _settle(tester, frames: 4);
    final fromTop = p.maxScrollExtent - p.pixels;
    api.entries = [...api.entries, _entry(45)];
    signals.onData!({'projectId': 'p1', 'change': 'message'});
    await _settle(tester);
    final after = _pos(tester);
    expect(after.maxScrollExtent - after.pixels, closeTo(fromTop, 1.0), reason: 'đoạn đang đọc đứng yên');
    expect(after.pixels, greaterThan(0), reason: 'không kéo xuống cuối');
  });
}
