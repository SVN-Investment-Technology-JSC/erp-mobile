import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_video_layout.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_pair_view.dart';

CallParticipantView p(String id, {bool local = false, bool screen = false}) =>
    CallParticipantView(identity: id, name: id, isLocal: local, screenOn: screen);

void main() {
  final me = p('me', local: true);
  final other = p('other');

  test('1-1 video: người kia là khung chính, mình là khung nhỏ', () {
    final l = pickPairLayout([me, other], isVideo: true, isMeeting: false)!;
    expect(l.main.identity, 'other');
    expect(l.pip.identity, 'me');
  });

  test('chạm hoán đổi; màn hình chia sẻ của người kia luôn là khung chính', () {
    final l = pickPairLayout([me, other], isVideo: true, isMeeting: false, swapped: true)!;
    expect(l.main.identity, 'me');
    final s = pickPairLayout([me, p('other', screen: true)], isVideo: true, isMeeting: false, swapped: true)!;
    expect(s.main.identity, 'other');
  });

  test('thoại, họp, nhóm, hoặc người kia chưa vào: không dùng bố cục 1-1', () {
    expect(pickPairLayout([me, other], isVideo: false, isMeeting: false), isNull);
    expect(pickPairLayout([me, other], isVideo: true, isMeeting: true), isNull);
    expect(pickPairLayout([me, other, p('c')], isVideo: true, isMeeting: false), isNull);
    expect(pickPairLayout([me], isVideo: true, isMeeting: false), isNull);
  });

  test('góc gần nhất', () {
    expect(nearestPipCorner(300, 50, 400, 800), PipCorner.topRight);
    expect(nearestPipCorner(50, 50, 400, 800), PipCorner.topLeft);
    expect(nearestPipCorner(50, 700, 400, 800), PipCorner.bottomLeft);
    expect(nearestPipCorner(300, 700, 400, 800), PipCorner.bottomRight);
  });

  testWidgets('CallPairView: khung nhỏ ở góc trên phải, chạm để hoán đổi, kéo tới góc dưới trái', (t) async {
    var swaps = 0;
    var corner = PipCorner.topRight;
    await t.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, set) => SizedBox(
          width: 400,
          height: 800,
          child: CallPairView(
            main: const ColoredBox(key: Key('main'), color: Colors.black),
            pip: const ColoredBox(key: Key('pipBody'), color: Colors.red),
            corner: corner,
            onCornerChanged: (v) => set(() => corner = v),
            onSwap: () => swaps++,
          ),
        ),
      ),
    ));
    final pip = find.byKey(const Key('call-pip'));
    final tl = t.getTopLeft(pip);
    final size = t.getSize(find.byKey(const Key('main')));
    expect(t.getTopRight(pip).dx, closeTo(size.width - 8, 0.5));
    expect(tl.dy, closeTo(8, 0.5));
    await t.tap(pip);
    expect(swaps, 1);
    await t.timedDrag(pip, Offset(-(size.width - 150), size.height - 250), const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(corner, PipCorner.bottomLeft);
    expect(t.getBottomLeft(pip).dx, closeTo(8, 0.5));
  });
}
