import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/shared/widgets/keyboard_dismisser.dart';

void main() {
  Future<void> pump(WidgetTester t, {required VoidCallback onPressed}) async {
    await t.pumpWidget(MaterialApp(
      builder: (context, child) => KeyboardDismisser(child: child!),
      home: Scaffold(
        body: Column(children: [
          const TextField(key: Key('field')),
          ElevatedButton(key: const Key('btn'), onPressed: onPressed, child: const Text('Gửi')),
          TextFieldTapRegion(child: TextButton(key: const Key('keep'), onPressed: () {}, child: const Text('Giữ'))),
          Expanded(child: ListView(children: [for (var i = 0; i < 40; i++) SizedBox(height: 50, child: Text('dòng $i'))])),
          const SizedBox(key: Key('empty'), height: 40, width: double.infinity),
        ]),
      ),
    ));
  }

  bool editing() => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

  testWidgets('bấm ô nhập thì focus, bấm vùng trống thì mất focus', (t) async {
    await pump(t, onPressed: () {});
    await t.tap(find.byKey(const Key('field')));
    await t.pump();
    expect(editing(), isTrue);
    await t.tap(find.byKey(const Key('empty')));
    await t.pump();
    expect(editing(), isFalse);
  });

  testWidgets('bấm nút vẫn chạy và ẩn bàn phím', (t) async {
    var n = 0;
    await pump(t, onPressed: () => n++);
    await t.tap(find.byKey(const Key('field')));
    await t.pump();
    await t.tap(find.byKey(const Key('btn')));
    await t.pump();
    expect(n, 1);
    expect(editing(), isFalse);
  });

  testWidgets('khung TextFieldTapRegion (soạn tin) giữ focus', (t) async {
    await pump(t, onPressed: () {});
    await t.tap(find.byKey(const Key('field')));
    await t.pump();
    await t.tap(find.byKey(const Key('keep')));
    await t.pump();
    expect(editing(), isTrue);
  });

  testWidgets('kéo danh sách thì ẩn bàn phím', (t) async {
    await pump(t, onPressed: () {});
    await t.tap(find.byKey(const Key('field')));
    await t.pump();
    await t.drag(find.text('dòng 3'), const Offset(0, -120));
    await t.pump();
    expect(editing(), isFalse);
  });

  testWidgets('hộp thoại (route trên Navigator) cũng ẩn bàn phím khi bấm ra ngoài ô nhập', (t) async {
    await t.pumpWidget(MaterialApp(
      builder: (context, child) => KeyboardDismisser(child: child!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: ctx,
              isScrollControlled: true,
              builder: (_) => const Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(key: Key('sheetField')),
                SizedBox(key: Key('sheetEmpty'), height: 80, width: double.infinity),
              ]),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('mở'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sheetField')));
    await t.pump();
    expect(editing(), isTrue);
    await t.tap(find.byKey(const Key('sheetEmpty')));
    await t.pump();
    expect(editing(), isFalse);
  });
}
