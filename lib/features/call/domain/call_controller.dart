import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'call_accept_logic.dart';
import 'call_api.dart';
import 'call_audio_logic.dart';
import 'call_files.dart';
import 'call_ringing_logic.dart';
import 'call_models.dart';
import 'call_state_merge.dart';
import 'call_room.dart';
import 'meeting_logic.dart';

/// Bộ điều khiển cuộc gọi — bản Dart của `CallController` (web `call-controller.ts`). Gom trạng thái mời/chuông (máy chủ
/// qua realtime) và phòng LiveKit (qua [CallRoom]) thành một trạng thái duy nhất cho giao diện. Không phụ thuộc widget nào,
/// nên thử nghiệm được bằng API giả + phòng giả.
///
/// Máy chủ là nguồn sự thật: mỗi `call.state` thay thế trạng thái cuộc gọi hiện tại; bị mời ra / cuộc kết thúc thì tự dọn
/// phòng. Một người chỉ ở một cuộc gọi một lúc. Chat trong cuộc gọi chỉ nằm trong bộ nhớ, hết cuộc là xoá.

/// Các giai đoạn: không gọi gì; màn xem trước; đang vào phòng; trong cuộc gọi; vừa kết thúc (hiện tóm tắt).
enum CallPhase { idle, preview, joining, inCall, ended }

enum CallLayout { grid, speaker }

/// Ý định của màn xem trước: gọi đi (`start`) hoặc nhận một cuộc gọi đến (`accept`).
class CallPreviewIntent {
  const CallPreviewIntent.start({required String this.conversationId, required this.media, required this.title})
      : call = null,
        meetingCode = null;

  /// Vào họp bằng link: không có hội thoại, không đổ chuông; luôn là phòng video (camera theo lựa chọn ở màn xem trước).
  const CallPreviewIntent.meeting({required String this.meetingCode, required this.title})
      : conversationId = null,
        media = CallMedia.video,
        call = null;

  CallPreviewIntent.accept(CallState this.call)
      : conversationId = call.conversationId,
        media = call.media,
        title = '',
        meetingCode = null;

  final String? conversationId;

  /// Mã cuộc họp khi là vào họp bằng link.
  final String? meetingCode;
  final CallMedia media;
  final String title;
  final CallState? call;

  bool get isAccept => call != null;
  bool get isMeeting => meetingCode != null;
}

class CallIncomingView {
  const CallIncomingView({required this.call, required this.ringTimeout, required this.receivedAt, required this.ringOn});

  final CallState call;
  final Duration ringTimeout;
  final DateTime receivedAt;

  /// Giá trị máy chủ gửi (`desktop`/`all`). Điện thoại luôn đổ chuông bất kể giá trị này.
  final String ringOn;
}

class CallEndedView {
  const CallEndedView({required this.text, this.reason});

  final String text;

  /// Lý do của máy chủ, hoặc `removed` / `lost`.
  final String? reason;
}

enum CallFileStatus { sending, receiving, ready, failed }

class CallChatFileState {
  const CallChatFileState({required this.status, required this.progress, required this.available});

  final CallFileStatus status;
  final double progress;

  /// Đã có nội dung tệp trong bộ nhớ để xem trước / lưu (tệp mình gửi có ngay; tệp nhận có khi nhận xong).
  final bool available;

  CallChatFileState copyWith({CallFileStatus? status, double? progress, bool? available}) => CallChatFileState(
        status: status ?? this.status,
        progress: progress ?? this.progress,
        available: available ?? this.available,
      );
}

/// Lựa chọn thiết bị (nhớ cho lần sau).
class CallPrefs {
  const CallPrefs({
    this.micOn = true,
    this.cameraOn = true,
    this.frontCamera = true,
    this.speakerOn = true,
    this.outputMuted = false,
    this.audioPick,
  });

  final bool micOn;
  final bool cameraOn;
  final bool frontCamera;

  /// Loa ngoài (true) hay loa trong (false) khi chưa có tai nghe.
  final bool speakerOn;

  /// Tắt loa: không phát tiếng người khác (chọn "Tắt loa" trong menu Loa); chọn lại loa thì bật tiếng.
  final bool outputMuted;

  /// Đường âm thanh người dùng chọn tay trong menu Loa (`null` = theo mặc định: tai nghe ưu tiên, rồi loa mặc định của cuộc gọi).
  final CallAudioRoute? audioPick;

  CallPrefs copyWith({
    bool? micOn,
    bool? cameraOn,
    bool? frontCamera,
    bool? speakerOn,
    bool? outputMuted,
    CallAudioRoute? audioPick,
    bool clearAudioPick = false,
  }) =>
      CallPrefs(
        micOn: micOn ?? this.micOn,
        cameraOn: cameraOn ?? this.cameraOn,
        frontCamera: frontCamera ?? this.frontCamera,
        speakerOn: speakerOn ?? this.speakerOn,
        outputMuted: outputMuted ?? this.outputMuted,
        audioPick: clearAudioPick ? null : (audioPick ?? this.audioPick),
      );

  /// Đổi theo một mục của menu Loa ([applyCallAudioRoute]).
  CallPrefs withAudioRoute(CallAudioRoute route) {
    final choice = applyCallAudioRoute(route, speakerOn: speakerOn, pick: audioPick);
    return copyWith(speakerOn: choice.speakerOn, outputMuted: choice.muted, audioPick: choice.pick, clearAudioPick: choice.pick == null);
  }

  CallJoinMedia toJoin({bool callKit = false}) => CallJoinMedia(
        micOn: micOn,
        cameraOn: cameraOn,
        frontCamera: frontCamera,
        speakerOn: speakerOn,
        outputMuted: outputMuted,
        audioPick: audioPick,
        callKit: callKit,
      );
}

/// Tệp người dùng chọn để gửi (đọc nội dung khi cần, sau khi đã kiểm tên/dung lượng).
class CallLocalFile {
  const CallLocalFile({required this.name, required this.size, required this.read, this.mimeType});

  final String name;
  final int size;
  final String? mimeType;
  final Future<Uint8List> Function() read;
}

/// Các khoảng thời gian (thử nghiệm truyền số nhỏ).
class CallTimings {
  const CallTimings({
    this.incomingGrace = const Duration(seconds: 3),
    this.heartbeat = kCallHeartbeatInterval,
    this.notice = const Duration(seconds: 8),
    this.rejoinDelays = const [Duration(milliseconds: 1500), Duration(seconds: 4), Duration(seconds: 9)],
    this.remoteConnectWait = const Duration(seconds: 10),
    this.remoteRetryDelay = const Duration(milliseconds: 400),
    this.meetingConnectWait = const Duration(seconds: 12),
    this.acceptWait = const Duration(seconds: 12),
    this.answerPoll = const Duration(seconds: 3),
  });

  final Duration incomingGrace;
  final Duration heartbeat;
  final Duration notice;
  final List<Duration> rejoinDelays;

  /// Nhận cuộc gọi từ thông báo (app vừa mở, socket chưa nối): chờ socket nối tối đa chừng này rồi mới báo lỗi mạng.
  final Duration remoteConnectWait;
  final Duration remoteRetryDelay;

  /// Vào họp khi socket chưa nối: thử lại tối đa chừng này.
  final Duration meetingConnectWait;

  /// Nhận cuộc gọi qua REST mà mạng chập chờn: thử lại tối đa chừng này rồi báo "Không kết nối được".
  final Duration acceptWait;

  /// Gọi đi mà chưa ai bắt máy: hỏi lại máy chủ dày cỡ này (thay vì nhịp tim thường) — lỡ gói `call.state` "đã nhận" qua socket thì
  /// tối đa chừng này giây là hết "Đang gọi..." và nhạc chờ. Không bao giờ thưa hơn [heartbeat].
  final Duration answerPoll;

  Duration get _tick => answerPoll < heartbeat ? answerPoll : heartbeat;
}

/// Lời nhắn khi mic/camera lỗi (quyền bị từ chối, thiết bị bận...).
String describeCallMediaProblem(Object error, String? kind) {
  final text = error.toString().toLowerCase();
  final what = kind == 'camera' ? 'camera' : kind == 'mic' ? 'micro' : 'micro/camera';
  if (text.contains('permission') || text.contains('notallowed') || text.contains('denied') || text.contains('not allowed')) {
    return 'Ứng dụng chưa được cấp quyền dùng $what. Vào Cài đặt của điện thoại > Ứng dụng > SVN ERP > Quyền để bật, rồi thử lại.';
  }
  if (text.contains('notreadable') || text.contains('in use') || text.contains('busy')) {
    return 'Không mở được $what: thiết bị đang bị ứng dụng khác dùng.';
  }
  return 'Không bật được $what. Bạn vẫn ở trong cuộc gọi, có thể thử lại.';
}

const int _chatKeep = 300;

class CallController extends ChangeNotifier {
  CallController({
    required this.me,
    required CallApi api,
    required CallRoom Function(CallRoomHandlers handlers) createRoom,
    String Function(String userId)? nameOf,
    DateTime Function()? now,
    CallTimings timings = const CallTimings(),
    CallPrefs prefs = const CallPrefs(),
    void Function(CallPrefs prefs)? savePrefs,
  })  : _api = api,
        _createRoom = createRoom,
        _nameOf = nameOf ?? ((id) => id),
        _now = now ?? DateTime.now,
        _timings = timings,
        _prefs = prefs,
        _savePrefs = savePrefs;

  final String me;
  final CallApi _api;
  final CallRoom Function(CallRoomHandlers handlers) _createRoom;
  String Function(String userId) _nameOf;
  final DateTime Function() _now;
  final CallTimings _timings;
  final void Function(CallPrefs prefs)? _savePrefs;
  final Random _rng = Random();

  bool _enabled = false;
  int _maxParticipants = kCallDefaultMaxParticipants;
  CallPhase _phase = CallPhase.idle;
  CallState? _call;
  CallIncomingView? _incoming;
  CallPreviewIntent? _preview;
  CallPrefs _prefs;
  String? _error;
  String? _notice;
  CallEndedView? _ended;
  CallConnection _connection = CallConnection.connecting;
  List<CallParticipantView> _participants = const [];
  List<String> _activeSpeakers = const [];
  bool _micOn = false;
  bool _cameraOn = false;
  CallLayout _layout = CallLayout.grid;
  String? _pinned;
  List<CallChatMessage> _chat = const [];
  Map<String, CallChatFileState> _chatFiles = const {};
  int _unreadChat = 0;
  bool _isHost = false;

  CallRoom? _room;
  Timer? _heartbeatTimer;
  Timer? _incomingTimer;
  Timer? _noticeTimer;
  bool _chatOpen = false;
  final Map<String, Uint8List> _fileBytes = {};
  CallJoinMedia? _joinChoice;
  bool _rejoining = false;
  bool _disposed = false;
  String? _remoteCallId;

  /// Cuộc gọi đang được nhận qua [confirmPreview] (hộp cuộc gọi đến đã đóng, máy chủ chưa xác nhận nên [_call] còn trống).
  String? _acceptingCallId;
  String _remoteCaller = '';
  String? _meetingCode;
  String? _meetingTitle;

  /// Cuộc đang vào được nhận từ màn hình cuộc gọi của hệ thống (iOS CallKit): âm thanh do CallKit bật/tắt.
  bool _viaCallKit = false;

  /// Đo thời gian từ lúc bấm nghe tới lúc có tiếng (nhật ký chẩn đoán).
  Stopwatch? _joinClock;

  /// Cuộc đến đã xử lý ở máy này (nhận / từ chối / tắt / kết thúc): danh sách `calls/ringing` đến muộn không được dựng lại hộp.
  final List<String> _resolvedIncoming = [];

  /// Gọi khi một cuộc đến kết thúc mà mình không nhận (hết chuông / người gọi huỷ), để chống báo trùng với gói FCM `call.missed`.
  void Function(CallState call)? onMissedCall;

  bool get enabled => _enabled;
  int get maxParticipants => _maxParticipants;
  CallPhase get phase => _phase;
  CallState? get call => _call;
  CallIncomingView? get incoming => _incoming;
  CallPreviewIntent? get preview => _preview;
  CallPrefs get prefs => _prefs;
  String? get error => _error;
  String? get notice => _notice;
  CallEndedView? get ended => _ended;
  CallConnection get connection => _connection;
  List<CallParticipantView> get participants => _participants;
  List<String> get activeSpeakers => _activeSpeakers;
  bool get micOn => _micOn;
  bool get cameraOn => _cameraOn;
  CallLayout get layout => _layout;
  String? get pinned => _pinned;
  List<CallChatMessage> get chat => _chat;
  Map<String, CallChatFileState> get chatFiles => _chatFiles;
  int get unreadChat => _unreadChat;
  bool get isHost => _isHost;

  /// Nhận từ CallKit (iOS): âm thanh do màn hình cuộc gọi của hệ thống điều khiển.
  bool get viaCallKit => _viaCallKit;

  /// Mạng của mình (hoặc người kia trong cuộc gọi đôi) đang yếu: hiện chỉ báo "Mạng yếu".
  bool get networkWeak {
    if (_phase != CallPhase.inCall) return false;
    CallNetworkQuality local = CallNetworkQuality.unknown;
    final remotes = <CallNetworkQuality>[];
    for (final p in _participants) {
      if (p.isLocal) {
        local = p.quality;
      } else {
        remotes.add(p.quality);
      }
    }
    return callNetworkWeak(local, remotes, pair: remotes.length <= 1);
  }

  /// Đang nhận một cuộc gọi từ thông báo và chờ socket nối / máy chủ xác nhận (màn "Đang kết nối...").
  bool get isConnectingRemote => _remoteCallId != null && _phase == CallPhase.joining && _call == null;
  String? get remoteCallId => _remoteCallId;

  /// Id cuộc gọi máy này đang ở trong hoặc đang vào (kể cả khoảnh khắc vừa bấm Nghe: hộp cuộc gọi đến đã đóng mà máy chủ chưa
  /// xác nhận). Dùng để KHÔNG coi cuộc vừa nhận là "đã bỏ" (iOS: tắt nhầm màn CallKit vừa bấm Nghe → mất tiếng, tự tắt).
  String? get activeCallId {
    if (_phase == CallPhase.idle || _phase == CallPhase.ended) return null;
    return _call?.callId ?? _remoteCallId ?? (_phase == CallPhase.joining ? _acceptingCallId : null) ?? _preview?.call?.callId;
  }
  String get remoteCaller => _remoteCaller;
  String nameOf(String userId) => _nameOf(userId);

  /// Đang bận (đang xem trước / đang gọi / đang đổ chuông): khoá nút gọi.
  bool get busy => _phase != CallPhase.idle || _incoming != null;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _markResolved(String callId) {
    if (callId.isEmpty || _resolvedIncoming.contains(callId)) return;
    _resolvedIncoming.add(callId);
    if (_resolvedIncoming.length > 30) _resolvedIncoming.removeAt(0);
  }

  /// Cấu hình của máy chủ (bật/tắt tính năng, số người tối đa). `null` = chưa biết / lỗi → ẩn nút gọi.
  void setConfig(CallConfig? config) {
    _enabled = config?.enabled ?? false;
    if (config != null) _maxParticipants = config.maxParticipants;
    _emit();
  }

  void setNameResolver(String Function(String userId) nameOf) {
    _nameOf = nameOf;
    _emit();
  }

  void setPrefs(CallPrefs prefs) {
    _prefs = prefs;
    _emit();
  }

  @override
  void dispose() {
    _cleanup();
    _clearIncomingTimer();
    _noticeTimer?.cancel();
    _disposed = true;
    super.dispose();
  }

  /* ------------------------------------------------------------ bắt đầu và nhận */

  /// Bấm nút gọi: mở màn xem trước (chưa gọi ai).
  void beginStart(String conversationId, CallMedia media, String title, {bool group = false}) {
    if (!_enabled) return _fail('Tính năng gọi chưa được bật cho công ty của bạn.');
    if (busy) return _fail('Bạn đang trong một cuộc gọi khác.');
    _openPreview(
      CallPreviewIntent.start(conversationId: conversationId, media: media, title: title),
      // Gọi thoại không tự bật camera; loa ngoài mặc định cho gọi video và gọi nhóm, loa trong cho gọi thoại 1-1.
      _prefs.copyWith(cameraOn: media == CallMedia.video, speakerOn: callDefaultSpeakerOn(media: media, group: group)),
    );
  }

  /// Mở màn xem trước mic/camera để vào họp bằng link [code] (tên [title] chỉ để hiển thị).
  void beginMeeting(String code, String title) {
    if (!_enabled) return _fail('Tính năng họp chưa được bật cho công ty của bạn.');
    if (busy) return _fail('Bạn đang trong một cuộc gọi khác.');
    _openPreview(
      CallPreviewIntent.meeting(meetingCode: code, title: title),
      // Họp: micro theo lần trước, camera theo lần trước, loa ngoài.
      _prefs.copyWith(speakerOn: true),
    );
  }

  /// Đang xem trước / ở trong một cuộc họp bằng link.
  bool get isMeeting => (_call?.isMeeting ?? false) || (_preview?.isMeeting ?? false) || (_preview?.call?.isMeeting ?? false);

  /// Tên cuộc họp (máy chủ gửi hoặc tên đã tra lúc mở link).
  String get meetingTitle {
    final fromCall = _call?.meetingTitle;
    if (fromCall != null && fromCall.isNotEmpty) return fromCall;
    final invited = _preview?.call?.meetingTitle;
    if (invited != null && invited.isNotEmpty) return invited;
    return _preview?.isMeeting == true ? _preview!.title : (_meetingTitle ?? '');
  }

  /// Mã cuộc họp đang tham gia (để chia sẻ lại link trong cuộc họp).
  String? get meetingCode => _call?.meetingCode ?? _preview?.meetingCode ?? _preview?.call?.meetingCode ?? _meetingCode;

  /// Nhận cuộc gọi đến. [withPreview]: qua màn xem trước; không thì vào ngay với mic theo lần trước, camera chỉ khi là
  /// cuộc gọi video VÀ lần trước đang bật.
  Future<void> beginAccept({bool withPreview = false, bool viaCallKit = false}) async {
    final incoming = _incoming;
    if (incoming == null || _phase != CallPhase.idle) return;
    _viaCallKit = viaCallKit;
    _joinClock = Stopwatch()..start();
    _clearIncomingTimer();
    _incoming = null;
    _markResolved(incoming.call.callId);
    final video = incoming.call.media == CallMedia.video;
    if (withPreview) {
      _openPreview(
        CallPreviewIntent.accept(incoming.call),
        _prefs.copyWith(cameraOn: video && _prefs.cameraOn, speakerOn: _defaultSpeakerFor(incoming.call)),
      );
      return;
    }
    await confirmPreview(
      _prefs.copyWith(cameraOn: video && _prefs.cameraOn, speakerOn: _defaultSpeakerFor(incoming.call)),
      forced: CallPreviewIntent.accept(incoming.call),
    );
  }

  /// Nhận cuộc gọi từ **thông báo / CallKit** (bấm Nghe / bấm thân thông báo, kể cả khi app vừa được mở từ trạng thái tắt hẳn
  /// nên chưa có `call.incoming` trên socket). Hiện "Đang kết nối...".
  ///
  /// Nhận ngay ([withPreview] = `false`): gọi REST `POST /calls/:id/accept` — nhận + thẻ vào phòng trong MỘT lượt, KHÔNG chờ
  /// socket (socket được [CallService] ép nối lại song song) — rồi vào phòng LiveKit ngay. Máy chủ cũ (404) thì lùi về đường
  /// cũ: chờ socket nối tối đa [CallTimings.remoteConnectWait], nhận qua socket, lấy thẻ. Mạng chập chờn thì thử lại tối đa
  /// [CallTimings.acceptWait] rồi báo câu rõ ràng (không xoay mãi).
  ///
  /// Xem trước ([withPreview] = `true`): lấy trạng thái cuộc gọi (HTTP `calls/ringing`, không có thì nhịp tim socket) rồi
  /// mở màn xem trước; chỉ nhận khi người dùng bấm.
  ///
  /// [allowCamera] = `false`: nhận từ màn hình cuộc gọi của hệ thống khi app ở nền / máy khoá (iOS không cho mở camera lúc
  /// đó), vào phòng chỉ với micro; bật camera sau trong cuộc gọi. [viaCallKit]: nhận từ CallKit — âm thanh chỉ chạy trong
  /// khoảng CallKit bật phiên âm thanh (xem `LiveKitCallRoom`).
  Future<void> beginAcceptRemote(
    String callId, {
    bool withPreview = true,
    String callerName = '',
    bool allowCamera = true,
    bool viaCallKit = false,
  }) async {
    if (callId.isEmpty || _disposed) return;
    final incoming = _incoming;
    if (incoming != null) {
      // Socket đã báo cuộc gọi này: dùng luôn hộp đang hiện.
      if (incoming.call.callId == callId && _phase == CallPhase.idle) {
        await beginAccept(withPreview: withPreview, viaCallKit: viaCallKit);
      }
      return;
    }
    if (_phase != CallPhase.idle) return;
    _phase = CallPhase.joining;
    _remoteCallId = callId;
    _remoteCaller = callerName;
    _viaCallKit = viaCallKit;
    _joinClock = Stopwatch()..start();
    _call = null;
    _error = null;
    _ended = null;
    _emit();
    bool stale() => _disposed || _remoteCallId != callId || _phase != CallPhase.joining || _call != null;

    if (!withPreview) {
      final rest = await _acceptViaRest(callId);
      if (stale()) {
        // Người dùng đã bấm huỷ trong lúc đang nhận: máy chủ có thể đã tính là nhận → rời luôn.
        if (rest.ack.ok && !_disposed && _call == null) unawaited(_api.end(callId));
        return;
      }
      if (!rest.unsupported) {
        _remoteCallId = null;
        if (!rest.ack.ok) {
          _showRemoteEnded(callAcceptFailureText(rest.ack));
          return;
        }
        final call = rest.ack.call!;
        final video = call.media == CallMedia.video;
        final prefs = _prefs.copyWith(cameraOn: video && _prefs.cameraOn && allowCamera, speakerOn: _defaultSpeakerFor(call));
        await _enterCall(call, prefs, token: rest.token);
        return;
      }
    } else {
      // Xem trước: trạng thái thật qua HTTP trước (không chờ socket).
      final call = await _ringingStateOf(callId);
      if (stale()) return;
      if (call != null) {
        _remoteCallId = null;
        final video = call.media == CallMedia.video;
        _openPreview(
          CallPreviewIntent.accept(call),
          _prefs.copyWith(cameraOn: video && _prefs.cameraOn && allowCamera, speakerOn: _defaultSpeakerFor(call)),
        );
        return;
      }
    }

    // Máy chủ cũ / không tìm thấy qua HTTP: đường socket như trước.
    final ack = await _heartbeatWhenConnected(callId);
    if (stale()) return;
    _remoteCallId = null;
    if (!ack.ok && ack.error == 'unavailable') {
      _showRemoteEnded(ack.message);
      return;
    }
    final call = ack.ok ? ack.call : null;
    final mine = call?.statusOf(me);
    if (call == null || call.isEnded || mine != 'invited') {
      _showRemoteEnded(_remoteUnavailableText(ack, call, mine));
      return;
    }
    final video = call.media == CallMedia.video;
    final prefs = _prefs.copyWith(cameraOn: video && _prefs.cameraOn && allowCamera, speakerOn: _defaultSpeakerFor(call));
    if (withPreview) {
      _openPreview(CallPreviewIntent.accept(call), prefs);
      return;
    }
    await confirmPreview(prefs, forced: CallPreviewIntent.accept(call));
  }

  /// App vừa khởi động lại (bị hệ điều hành tắt / văng) giữa một cuộc gọi MÀ MÁY NÀY đang ở trong ([callId] lấy từ cờ đã lưu
  /// trên máy): máy chủ còn giữ mình trong cuộc (chờ nối lại / chờ nhịp tim) thì vào lại phòng ngay, như Zalo — không để bên kia
  /// nói vào khoảng không. Camera tắt khi vào lại. Trả `true` nếu đang vào lại.
  Future<bool> resumeActive(String callId) async {
    if (_disposed || callId.isEmpty || _phase != CallPhase.idle || _incoming != null) return false;
    final ack = await _api.heartbeat(callId);
    final call = ack.ok ? ack.call : null;
    if (_disposed || _phase != CallPhase.idle || _incoming != null) return false;
    if (call == null || call.isEnded || call.statusOf(me) != 'joined') return false;
    _joinClock = Stopwatch()..start();
    _viaCallKit = false;
    _phase = CallPhase.joining;
    _error = null;
    _ended = null;
    _emit();
    await _enterCall(call, _prefs.copyWith(cameraOn: false, speakerOn: _defaultSpeakerFor(call)));
    return true;
  }

  /// Nhận qua REST, thử lại khi mạng chập chờn (tối đa [CallTimings.acceptWait]).
  Future<CallAcceptResult> _acceptViaRest(String callId) async {
    final clock = Stopwatch()..start();
    var result = await _api.acceptWithToken(callId);
    while (!_disposed && result.retryable && clock.elapsed < _timings.acceptWait) {
      await Future<void>.delayed(_timings.remoteRetryDelay);
      if (_disposed) break;
      result = await _api.acceptWithToken(callId);
    }
    return result;
  }

  /// Nhận: REST một lượt (kèm thẻ), máy chủ cũ thì socket `call.accept`.
  Future<({CallAck ack, CallTokenResponse? token})> _accept(String callId) async {
    final rest = await _acceptViaRest(callId);
    if (!rest.unsupported) return (ack: rest.ack, token: rest.token);
    return (ack: await _api.accept(callId), token: null);
  }

  /// Trạng thái cuộc gọi [callId] đang đổ chuông cho mình theo HTTP `calls/ringing` (`null` nếu không thấy / lỗi).
  Future<CallState?> _ringingStateOf(String callId) async {
    try {
      for (final item in await _api.ringing()) {
        final call = item.call;
        if (call.callId == callId && !call.isEnded && call.statusOf(me) == 'invited') return call;
      }
    } catch (_) {}
    return null;
  }

  /// Đã nhận xong (máy chủ trả trạng thái): lưu lựa chọn và vào phòng ngay.
  Future<void> _enterCall(CallState call, CallPrefs choice, {CallTokenResponse? token}) async {
    _prefs = choice;
    _savePrefs?.call(choice);
    _preview = null;
    _meetingCode = null;
    _meetingTitle = null;
    _clearChat();
    _call = call;
    _isHost = call.hostId.toLowerCase() == me.toLowerCase();
    _pinned = null;
    _emit();
    _joinChoice = choice.toJoin(callKit: _viaCallKit);
    await _joinRoom(call, _joinChoice!, token: token);
  }

  /// Chờ socket nối (vừa mở app): nhịp tim trả "chưa kết nối" thì thử lại, tối đa [CallTimings.remoteConnectWait].
  Future<CallAck> _heartbeatWhenConnected(String callId) async {
    final clock = Stopwatch()..start();
    var ack = await _api.heartbeat(callId);
    while (!_disposed &&
        _remoteCallId == callId &&
        !ack.ok &&
        ack.error == 'unavailable' &&
        clock.elapsed < _timings.remoteConnectWait) {
      await Future<void>.delayed(_timings.remoteRetryDelay);
      ack = await _api.heartbeat(callId);
    }
    return ack;
  }

  String _remoteUnavailableText(CallAck ack, CallState? call, String? mine) {
    if (!ack.ok && ack.error == 'forbidden') return 'Bạn không thuộc cuộc gọi này.';
    if (call != null && !call.isEnded) {
      if (mine == 'joined') return 'Cuộc gọi này đã được nhận ở một thiết bị khác của bạn.';
      return 'Bạn đã từ chối hoặc bỏ lỡ cuộc gọi này.';
    }
    return 'Cuộc gọi đã kết thúc: người gọi đã huỷ, hết giờ chuông hoặc đã được nhận ở nơi khác.';
  }

  void _showRemoteEnded(String text) {
    _phase = CallPhase.ended;
    _ended = CallEndedView(text: text, reason: 'hangup');
    _call = null;
    _connection = CallConnection.disconnected;
    _emit();
  }

  /// Bỏ cuộc nhận từ thông báo khi còn đang kết nối: coi như từ chối.
  void _cancelRemoteAccept() {
    final callId = _remoteCallId;
    if (callId == null) return;
    _remoteCallId = null;
    _phase = CallPhase.idle;
    _emit();
    unawaited(_api.decline(callId));
  }

  /// Tắt chuông ở máy này mà không báo máy chủ.
  void dismissIncoming([String? callId]) {
    final incoming = _incoming;
    if (incoming == null || (callId != null && incoming.call.callId != callId)) return;
    _clearIncomingTimer();
    _incoming = null;
    _markResolved(incoming.call.callId);
    _emit();
  }

  void _openPreview(CallPreviewIntent intent, CallPrefs prefs) {
    _phase = CallPhase.preview;
    _preview = intent;
    _error = null;
    _ended = null;
    _prefs = prefs;
    _emit();
  }

  /// Đổi lựa chọn ở màn xem trước (chưa vào phòng).
  void updatePreviewPrefs(CallPrefs prefs) {
    if (_phase != CallPhase.preview) return;
    _prefs = prefs;
    _emit();
  }

  /// Huỷ màn xem trước. Đang xem trước để NHẬN thì coi như từ chối.
  void cancelPreview() {
    final intent = _preview;
    if (_phase != CallPhase.preview) return;
    _phase = CallPhase.idle;
    _preview = null;
    _emit();
    if (intent != null && intent.isAccept) unawaited(_api.decline(intent.call!.callId));
  }

  /// Bấm "Gọi" / "Tham gia" ở màn xem trước (hoặc nhận ngay): lưu lựa chọn rồi vào cuộc.
  Future<void> confirmPreview(CallPrefs choice, {CallPreviewIntent? forced}) async {
    final intent = forced ?? _preview;
    if (intent == null) return;
    _prefs = choice;
    _savePrefs?.call(choice);
    _preview = null;
    _phase = CallPhase.joining;
    _acceptingCallId = intent.isAccept ? intent.call?.callId : null;
    _error = null;
    _ended = null;
    _emit();
    if (intent.isMeeting) {
      _meetingCode = intent.meetingCode;
      _meetingTitle = intent.title;
    } else {
      _meetingCode = null;
      _meetingTitle = null;
    }
    CallTokenResponse? token;
    final CallAck ack;
    if (intent.isMeeting) {
      _viaCallKit = false;
      ack = await _joinMeetingWhenConnected(intent.meetingCode!);
    } else if (intent.isAccept) {
      _joinClock ??= Stopwatch()..start();
      final accepted = await _accept(intent.call!.callId);
      ack = accepted.ack;
      token = accepted.token;
    } else {
      _viaCallKit = false;
      ack = await _api.invite(intent.conversationId!, intent.media);
    }
    if (_disposed) return;
    if (!ack.ok) {
      // Gọi đi mà máy bận: hiện màn "máy bận" như điện thoại (máy chủ đã ghi thẻ cuộc gọi và báo nhỡ cho người bận), không tắt lặng lẽ.
      if (!intent.isMeeting && !intent.isAccept && ack.error == 'busy') {
        _phase = CallPhase.ended;
        _ended = CallEndedView(text: ack.message.isNotEmpty ? ack.message : 'Người nhận đang bận.', reason: 'busy');
        _call = null;
        _connection = CallConnection.disconnected;
        _emit();
        return;
      }
      // Nhận mà cuộc gọi đã kết thúc: hiện màn "đã kết thúc" rõ ràng thay vì đóng lặng lẽ.
      if (intent.isAccept && callAcceptGone(ack)) {
        _showRemoteEnded(callAcceptFailureText(ack));
        return;
      }
      _phase = CallPhase.idle;
      _emit();
      return _fail(intent.isMeeting
          ? meetingErrorText(ack.error, serverMessage: ack.message)
          : intent.isAccept
              ? callAcceptFailureText(ack)
              : ack.message);
    }
    _clearChat();
    _call = ack.call;
    _isHost = ack.call!.hostId.toLowerCase() == me.toLowerCase();
    _pinned = null;
    _emit();
    _joinChoice = choice.toJoin(callKit: intent.isAccept && _viaCallKit);
    await _joinRoom(ack.call!, _joinChoice!, token: token);
  }

  /// Vào họp bằng socket: app vừa mở thì socket thường chưa nối, thử lại tối đa [CallTimings.remoteConnectWait] (~12 giây)
  /// trước khi báo mất mạng.
  Future<CallAck> _joinMeetingWhenConnected(String code) async {
    final clock = Stopwatch()..start();
    var ack = await _api.joinMeeting(code);
    while (!_disposed && !ack.ok && ack.error == 'unavailable' && clock.elapsed < _timings.meetingConnectWait) {
      await Future<void>.delayed(_timings.remoteRetryDelay);
      ack = await _api.joinMeeting(code);
    }
    return ack;
  }

  Future<void> _joinRoom(CallState call, CallJoinMedia media, {CallTokenResponse? token}) async {
    _cleanupRoom();
    final clock = _joinClock;
    final tokenAt = clock?.elapsedMilliseconds;
    var ticket = token;
    if (ticket == null) {
      try {
        ticket = await _api.token(call.callId);
      } catch (error) {
        final message = error is CallApiException ? error.message : 'Không vào được phòng cuộc gọi.';
        await _abortJoin(call, message);
        return;
      }
    }
    if (_disposed || _call?.callId != call.callId) return;
    final room = _createRoom(_roomHandlers());
    _room = room;
    final roomAt = clock?.elapsedMilliseconds;
    try {
      await room.connect(ticket.url, ticket.token, media);
    } catch (_) {
      if (_room == room) await _abortJoin(call, 'Không nối được tới máy chủ cuộc gọi. Kiểm tra mạng rồi thử lại.');
      return;
    }
    if (_disposed || _room != room) return;
    if (clock != null) {
      debugPrint('[Call] join ${call.callId}: accept ${tokenAt}ms, token ${roomAt}ms, room ${clock.elapsedMilliseconds}ms'
          '${token != null ? ' (REST accept+token)' : ''}${media.callKit ? ' [CallKit]' : ''}');
      _joinClock = null;
    }
    _phase = CallPhase.inCall;
    _connection = CallConnection.connected;
    _emit();
    _syncRoom();
    _startHeartbeat(call.callId);
  }

  Future<void> _abortJoin(CallState call, String message) async {
    _cleanupRoom();
    unawaited(_api.end(call.callId));
    _phase = CallPhase.idle;
    _call = null;
    _participants = const [];
    _emit();
    _fail(message);
  }

  /* ------------------------------------------------------------ sự kiện từ máy chủ */

  void onIncoming(CallIncoming message) {
    final call = message.call;
    if (_phase != CallPhase.idle || _incoming != null) return;
    if (call.initiatorId.toLowerCase() == me.toLowerCase() || call.isEnded) return;
    if (call.statusOf(me) != null && call.statusOf(me) != 'invited') return;
    _incoming = CallIncomingView(call: call, ringTimeout: message.ringTimeout, receivedAt: _now(), ringOn: message.ringOn);
    _notice = null;
    _emit();
    _clearIncomingTimer();
    // Lưới an toàn: máy chủ cũng gửi `call.state` kết thúc khi hết chuông.
    _incomingTimer = Timer(message.ringTimeout + _timings.incomingGrace, () {
      if (_incoming?.call.callId == call.callId) {
        _incoming = null;
        _markResolved(call.callId);
        _emit();
      }
    });
  }

  /// Nhặt cuộc gọi đang đổ chuông do máy chủ báo (`calls/ringing`) mà socket/push đã lỡ: dựng hộp Nhận/Từ chối như
  /// `call.incoming`, với thời gian chuông còn lại. Chỉ khi đang rảnh; bỏ qua cuộc đã xử lý ở máy này và các cuộc trong
  /// [skip]. Trả cuộc được nhặt (hoặc `null`).
  CallIncoming? adoptRinging(List<CallIncoming> items, {Set<String> skip = const {}}) {
    if (_disposed || _phase != CallPhase.idle || _incoming != null) return null;
    final picked = pickRingingCall(items, me: me, skip: {...skip, ..._resolvedIncoming});
    if (picked == null) return null;
    onIncoming(picked);
    return _incoming?.call.callId == picked.call.callId ? picked : null;
  }

  void onState(CallState call) {
    final mine = call.statusOf(me);
    final incoming = _incoming;
    if (incoming != null && incoming.call.callId == call.callId) {
      if (call.isEnded) {
        _clearIncomingTimer();
        _incoming = null;
        _markResolved(call.callId);
        _emit();
        final missed = call.endReason == 'cancelled' || call.endReason == 'timeout';
        _showNotice(missed ? 'Cuộc gọi ${call.media.label} nhỡ từ ${_nameOf(call.initiatorId)}.' : null);
        if (missed) onMissedCall?.call(call);
      } else if (mine != 'invited') {
        // Đã nhận hoặc từ chối ở thiết bị khác của mình.
        _clearIncomingTimer();
        _incoming = null;
        _markResolved(call.callId);
        _emit();
        if (mine == 'joined') _showNotice('Bạn đã nhận cuộc gọi này ở một thiết bị khác.');
      } else {
        _incoming = CallIncomingView(call: call, ringTimeout: incoming.ringTimeout, receivedAt: incoming.receivedAt, ringOn: incoming.ringOn);
        _emit();
      }
      return;
    }
    final currentId = _call?.callId ?? (_preview?.isAccept == true ? _preview!.call!.callId : null);
    if (currentId != call.callId) return;
    // Đang xem trước một cuộc đến mà người gọi đã huỷ / hết giờ / đã nhận ở máy khác.
    if (_phase == CallPhase.preview && _call == null) {
      if (call.isEnded || mine != 'invited') {
        _phase = CallPhase.idle;
        _preview = null;
        _emit();
        _showNotice(call.isEnded ? 'Cuộc gọi ${call.media.label} nhỡ từ ${_nameOf(call.initiatorId)}.' : null);
        if (call.isEnded) onMissedCall?.call(call);
      }
      return;
    }
    if (_call == null || _phase == CallPhase.ended) return;
    // Đã biết bên kia bắt máy (gói trước, hoặc thấy họ trong phòng LiveKit) mà gói này chưa có `answeredAt`: gói cũ đến muộn —
    // bỏ, không quay lại "Đang gọi...". Máy chủ không bao giờ xoá `answeredAt` của một cuộc chưa kết thúc.
    if (!call.isEnded && call.answeredAt == null && _call!.callId == call.callId && _call!.answeredAt != null) return;
    _call = call;
    _isHost = call.hostId.toLowerCase() == me.toLowerCase();
    _emit();
    if (call.isEnded) return _finish(call);
    if (mine == 'left' || mine == 'declined' || mine == 'missed') {
      _endLocal(const CallEndedView(text: 'Bạn đã rời cuộc gọi.', reason: 'removed'), call);
    }
  }

  void _finish(CallState call) {
    if (call.isMeeting) {
      _endLocal(
        CallEndedView(
          text: call.endReason == 'host_ended' ? 'Chủ phòng đã kết thúc cuộc họp.' : 'Cuộc họp đã kết thúc.',
          reason: call.endReason,
        ),
        call,
      );
      return;
    }
    final answered = call.answeredAt != null ? DateTime.tryParse(call.answeredAt!) : null;
    final endedAt = call.endedAt != null ? DateTime.tryParse(call.endedAt!) : null;
    final duration = answered != null && endedAt != null ? endedAt.difference(answered) : Duration.zero;
    final String text;
    switch (call.endReason) {
      case 'declined':
        text = 'Người nhận đã từ chối cuộc gọi.';
      case 'timeout':
        text = 'Không ai bắt máy.';
      case 'cancelled':
        text = 'Cuộc gọi đã huỷ.';
      case 'busy':
        text = 'Người nhận đang bận.';
      case 'host_ended':
        text = 'Chủ phòng đã kết thúc cuộc gọi.';
      default:
        text = duration > Duration.zero ? 'Cuộc gọi đã kết thúc · ${formatCallDuration(duration)}' : 'Cuộc gọi đã kết thúc.';
    }
    _endLocal(CallEndedView(text: text, reason: call.endReason), call);
  }

  void _endLocal(CallEndedView ended, CallState call) {
    _cleanup();
    _phase = CallPhase.ended;
    _ended = ended;
    _call = call;
    _participants = const [];
    _connection = CallConnection.disconnected;
    _emit();
    _showNotice(null);
  }

  /// Đóng thẻ "Cuộc gọi đã kết thúc".
  void dismissEnded() {
    if (_phase != CallPhase.ended) return;
    _phase = CallPhase.idle;
    _ended = null;
    _call = null;
    _emit();
  }

  /* ------------------------------------------------------------ thao tác trong cuộc gọi */

  Future<void> decline() async {
    final incoming = _incoming;
    if (incoming == null) return;
    _clearIncomingTimer();
    _incoming = null;
    _markResolved(incoming.call.callId);
    _emit();
    await _api.decline(incoming.call.callId);
  }

  /// Rời cuộc gọi (khi chưa ai nhận thì là "huỷ").
  Future<void> hangup() async {
    if (_call == null && isConnectingRemote) return _cancelRemoteAccept();
    final call = _call;
    if (call == null) return;
    if (_phase == CallPhase.joining) {
      // Chưa vào xong phòng: rời luôn ở máy mình.
      unawaited(_api.end(call.callId));
      _endLocal(const CallEndedView(text: 'Cuộc gọi đã kết thúc.', reason: 'hangup'), call);
      return;
    }
    final ack = await _api.end(call.callId);
    if (_call?.callId != call.callId || _phase == CallPhase.ended) return;
    if (callAckDone(ack)) {
      // REST `end` trả "đã xong" không kèm trạng thái: tự tóm tắt (gọi đôi có thời lượng; nhóm vẫn tiếp tục thì "đã rời").
      final others = call.participants.where((p) => p.userId.toLowerCase() != me.toLowerCase() && p.status == 'joined').length;
      final answered = call.answeredAt != null ? DateTime.tryParse(call.answeredAt!) : null;
      final String text;
      if (others > 1 || call.isMeeting) {
        text = 'Bạn đã rời cuộc gọi.';
      } else if (answered != null) {
        text = 'Cuộc gọi đã kết thúc · ${formatCallDuration(_now().difference(answered.toLocal()))}';
      } else {
        text = 'Cuộc gọi đã kết thúc.';
      }
      _endLocal(CallEndedView(text: text, reason: 'hangup'), call);
    } else if (!ack.ok) {
      _endLocal(const CallEndedView(text: 'Cuộc gọi đã kết thúc.', reason: 'hangup'), call);
    } else if (ack.call!.isEnded) {
      // `call.state` có thể đến sau hoặc không đến: dọn ngay theo ack.
      _finish(ack.call!);
    } else if (ack.call!.statusOf(me) != 'joined') {
      _endLocal(const CallEndedView(text: 'Bạn đã rời cuộc gọi.', reason: 'hangup'), ack.call!);
    }
  }

  Future<void> endForAll() async {
    final call = _call;
    if (call == null) return;
    final ack = await _api.end(call.callId, all: true);
    if (!ack.ok) _fail(ack.message);
  }

  Future<bool> addPeople(List<String> userIds) async {
    final call = _call;
    if (call == null || userIds.isEmpty) return false;
    final ack = await _api.add(call.callId, userIds);
    if (!ack.ok) {
      _fail(ack.message);
      return false;
    }
    _call = ack.call;
    _emit();
    return true;
  }

  Future<void> moderate(String userId, String action) async {
    final call = _call;
    if (call == null) return;
    final ack = await _api.moderate(call.callId, userId, action);
    if (!ack.ok) {
      _fail(ack.message);
    } else if (action == 'mute') {
      _showNotice('Đã tắt micro của ${_nameOf(userId)}.');
    }
  }

  Future<void> toggleMic() async {
    final room = _room;
    if (room == null) return;
    try {
      await room.setMic(!room.micEnabled);
      _rememberPrefs(_prefs.copyWith(micOn: room.micEnabled));
    } catch (error) {
      _fail(describeCallMediaProblem(error, 'mic'));
    }
    _keepSpeaker(room);
    _syncRoom();
  }

  /// Bật/tắt micro theo yêu cầu bên ngoài (nút tắt tiếng trên màn hình CallKit). Đã đúng trạng thái thì thôi.
  Future<void> setMicOn(bool on) async {
    final room = _room;
    if (room == null || room.micEnabled == on) return;
    await toggleMic();
  }

  Future<void> toggleCamera() async {
    final room = _room;
    if (room == null) return;
    try {
      await room.setCamera(!room.cameraEnabled, frontCamera: _prefs.frontCamera);
      _rememberPrefs(_prefs.copyWith(cameraOn: room.cameraEnabled));
    } catch (error) {
      _fail(describeCallMediaProblem(error, 'camera'));
    }
    _keepSpeaker(room);
    _syncRoom();
  }

  /// Đổi camera trước/sau.
  Future<void> switchCamera() async {
    final front = !_prefs.frontCamera;
    _rememberPrefs(_prefs.copyWith(frontCamera: front));
    final room = _room;
    if (room == null || !room.cameraEnabled) return;
    try {
      await room.switchCamera(frontCamera: front);
    } catch (error) {
      _fail(describeCallMediaProblem(error, 'camera'));
    }
    _keepSpeaker(room);
    _syncRoom();
  }

  /// Loa mặc định khi nhận cuộc gọi: video / nhóm → loa ngoài, thoại 1-1 → loa trong.
  bool _defaultSpeakerFor(CallState call) => callDefaultSpeakerOn(media: call.media, group: callIsGroup(call));

  /// Bật/tắt mic, camera có thể làm hệ thống đổi lại đường âm thanh: áp lại lựa chọn loa đang có.
  void _keepSpeaker(CallRoom room) {
    unawaited(_applyAudio(room));
  }

  /// Áp lựa chọn loa của người dùng (loa ngoài/trong, đường chọn tay, tắt loa) lên phòng; lỗi từng bước bị nuốt.
  Future<void> _applyAudio(CallRoom room) async {
    final pick = _prefs.audioPick;
    try {
      await room.setSpeaker(_prefs.speakerOn);
    } catch (_) {}
    if (pick != null) {
      try {
        await room.routeAudio(pick);
      } catch (_) {}
    }
    try {
      await room.setOutputMuted(_prefs.outputMuted);
    } catch (_) {}
  }

  /// Loa ngoài / loa trong.
  Future<void> toggleSpeaker() async {
    final on = !_prefs.speakerOn;
    _prefs = _prefs.copyWith(speakerOn: on);
    _emit();
    try {
      await _room?.setSpeaker(on);
    } catch (_) {
      _fail('Chưa đổi được loa.');
    }
  }

  /// Chọn một mục của menu Loa (loa trong / loa ngoài / tai nghe / tắt loa) giữa cuộc gọi.
  Future<void> selectAudioRoute(CallAudioRoute route) async {
    _prefs = _prefs.withAudioRoute(route);
    _emit();
    final room = _room;
    if (room == null) return;
    try {
      await _applyAudio(room);
    } catch (_) {
      _fail('Chưa đổi được loa.');
    }
  }

  void setLayout(CallLayout layout) {
    _layout = layout;
    _emit();
  }

  /// Ghim một người (chuyển sang chế độ diễn giả); `null` để bỏ ghim.
  void pin(String? identity) {
    _pinned = identity;
    if (identity != null) _layout = CallLayout.speaker;
    _emit();
  }

  void setChatOpen(bool open) {
    _chatOpen = open;
    if (open && _unreadChat != 0) {
      _unreadChat = 0;
      _emit();
    }
  }

  String _newId() {
    final a = _now().microsecondsSinceEpoch.toRadixString(36);
    final b = _rng.nextInt(1 << 32).toRadixString(36);
    return '$a-$b';
  }

  void _pushChat(CallChatMessage message, {CallChatFileState? fileState, bool unread = false}) {
    final all = [..._chat, message];
    final files = Map<String, CallChatFileState>.from(_chatFiles);
    if (fileState != null) files[message.id] = fileState;
    if (all.length > _chatKeep) {
      final dropped = all.sublist(0, all.length - _chatKeep);
      for (final old in dropped) {
        _fileBytes.remove(old.id);
        files.remove(old.id);
      }
      _chat = all.sublist(all.length - _chatKeep);
    } else {
      _chat = all;
    }
    _chatFiles = files;
    if (unread) _unreadChat = _chatOpen ? 0 : _unreadChat + 1;
    _emit();
  }

  /// Xoá sạch chat của cuộc gọi: tin, tệp. Chat cuộc gọi không lưu lịch sử.
  void _clearChat() {
    _fileBytes.clear();
    _chat = const [];
    _chatFiles = const {};
    _unreadChat = 0;
    _emit();
  }

  void _updateFile(String id, CallChatFileState Function(CallChatFileState current) patch) {
    final current = _chatFiles[id];
    if (current == null) return;
    _chatFiles = {..._chatFiles, id: patch(current)};
    _emit();
  }

  /// Tệp đang đợi/đang truyền/đã có trong bộ nhớ, để chặn tràn bộ nhớ.
  int _heldFileBytes() {
    var total = 0;
    for (final message in _chat) {
      final file = message.file;
      final state = file != null ? _chatFiles[message.id] : null;
      if (file != null && state != null && (state.status != CallFileStatus.failed || state.available)) total += file.size;
    }
    return total;
  }

  Future<void> sendChat(String text) async {
    var body = text.trim();
    if (body.length > 2000) body = body.substring(0, 2000);
    final room = _room;
    if (body.isEmpty || room == null) return;
    final message = CallChatMessage(id: _newId(), from: me, text: body, at: _now().toUtc().toIso8601String());
    _pushChat(message);
    try {
      await room.sendChat(message);
    } catch (_) {
      _fail('Chưa gửi được tin trong cuộc gọi.');
    }
  }

  /// Gửi tệp vào chat cuộc gọi qua LiveKit (byte stream), không tải lên máy chủ. Tệp sai (rỗng, quá 20 MB, loại cấm) hoặc
  /// quá 5 tệp thì báo lỗi tiếng Việt và không gửi tệp đó.
  Future<void> sendFiles(List<CallLocalFile> files) async {
    final room = _room;
    if (room == null || _phase != CallPhase.inCall || files.isEmpty) return;
    if (files.length > kCallFileMaxCount) return _fail(kCallFileTooMany);
    final problems = <String>[];
    final queue = <({String id, String messageId, String name, String type, CallLocalFile file})>[];
    var held = _heldFileBytes();
    for (final file in files) {
      final name = sanitizeCallFileName(file.name);
      final problem = problemOfCallFile(name: name, size: file.size);
      if (problem != null) {
        problems.add(problem);
        continue;
      }
      if (held + file.size > kCallFileTotalMaxBytes) {
        problems.add('$name: $kCallFileMemoryFull');
        continue;
      }
      held += file.size;
      final messageId = _newId();
      final id = '$me:$messageId';
      final type = callFileTypeOf(name, file.mimeType);
      _pushChat(
        CallChatMessage(id: id, from: me, text: '', at: _now().toUtc().toIso8601String(), file: CallChatFile(id: id, name: name, size: file.size, type: type)),
        fileState: const CallChatFileState(status: CallFileStatus.sending, progress: 0, available: false),
      );
      queue.add((id: id, messageId: messageId, name: name, type: type, file: file));
    }
    if (problems.isNotEmpty) _fail(problems.join(' '));
    for (final item in queue) {
      try {
        final bytes = await item.file.read();
        if (bytes.length != item.file.size) throw StateError('size');
        if (!_chatFiles.containsKey(item.id)) continue;
        _fileBytes[item.id] = bytes;
        _updateFile(item.id, (s) => s.copyWith(available: true));
        final current = _room;
        if (current == null) throw StateError('room');
        await current.sendFile(
          messageId: item.messageId,
          name: item.name,
          type: item.type,
          bytes: bytes,
          onProgress: (p) => _updateFile(item.id, (s) => s.copyWith(progress: p)),
        );
        _updateFile(item.id, (s) => s.copyWith(status: CallFileStatus.ready, progress: 1));
      } catch (_) {
        _updateFile(item.id, (s) => s.copyWith(status: CallFileStatus.failed));
        _fail('Chưa gửi được tệp ${item.name}.');
      }
    }
  }

  /// Nội dung một tệp trong chat (để xem trước / lưu); `null` nếu chưa có.
  Uint8List? fileBytes(String id) => _fileBytes[id];

  bool _acceptIncomingFile(CallIncomingFile incoming) {
    final call = _call;
    if (_phase != CallPhase.inCall || call == null || incoming.from.toLowerCase() == me.toLowerCase()) return false;
    if (call.statusOf(incoming.from) != 'joined') return false;
    final name = sanitizeCallFileName(incoming.name);
    if (problemOfCallFile(name: name, size: incoming.size) != null) return false;
    if (_chatFiles.containsKey(incoming.id) || _chat.any((m) => m.id == incoming.id)) return false;
    if (_heldFileBytes() + incoming.size > kCallFileTotalMaxBytes) {
      _fail('${_nameOf(incoming.from)} gửi tệp $name nhưng bộ nhớ chứa tệp của cuộc gọi đã đầy, bạn không nhận được tệp này.');
      return false;
    }
    final file = CallChatFile(id: incoming.id, name: name, size: incoming.size, type: callFileTypeOf(name, incoming.type));
    _pushChat(
      CallChatMessage(id: incoming.id, from: incoming.from, text: '', at: _now().toUtc().toIso8601String(), file: file),
      fileState: const CallChatFileState(status: CallFileStatus.receiving, progress: 0, available: false),
      unread: true,
    );
    return true;
  }

  void _finishIncomingFile(String id, Uint8List bytes) {
    CallChatMessage? message;
    for (final m in _chat) {
      if (m.id == id) message = m;
    }
    final state = _chatFiles[id];
    if (message?.file == null || state?.status != CallFileStatus.receiving) return;
    if (bytes.length != message!.file!.size) {
      _updateFile(id, (s) => s.copyWith(status: CallFileStatus.failed));
      return;
    }
    _fileBytes[id] = bytes;
    _updateFile(id, (s) => s.copyWith(status: CallFileStatus.ready, progress: 1, available: true));
  }

  /// Mất phòng giữa chừng: tệp đang truyền/nhận dở coi là lỗi (tệp đã có thì giữ).
  void _failFilesInFlight() {
    final stuck = _chatFiles.entries
        .where((e) => e.value.status == CallFileStatus.sending || e.value.status == CallFileStatus.receiving)
        .map((e) => e.key)
        .toList();
    if (stuck.isEmpty) return;
    final next = Map<String, CallChatFileState>.from(_chatFiles);
    for (final id in stuck) {
      next[id] = next[id]!.copyWith(status: CallFileStatus.failed);
    }
    _chatFiles = next;
    _emit();
  }

  void dismissError() {
    if (_error == null) return;
    _error = null;
    _emit();
  }

  /* ------------------------------------------------------------ phòng LiveKit */

  CallRoomHandlers _roomHandlers() => CallRoomHandlers(
        onChange: _syncRoom,
        onChat: (message) {
          if (message.from.toLowerCase() == me.toLowerCase()) return;
          // Chỉ tin chữ: tệp chỉ đi qua byte stream, tin trên kênh chat không được tự khai có tệp.
          _pushChat(CallChatMessage(id: message.id, from: message.from, text: message.text, at: message.at), unread: true);
        },
        onFileStart: _acceptIncomingFile,
        onFileProgress: (id, progress) {
          if (_chatFiles[id]?.status == CallFileStatus.receiving) _updateFile(id, (s) => s.copyWith(progress: progress));
        },
        onFileDone: _finishIncomingFile,
        onFileFailed: (id) {
          if (_chatFiles[id]?.status == CallFileStatus.receiving) {
            _updateFile(id, (s) => s.copyWith(status: CallFileStatus.failed));
          }
        },
        onConnection: (state) {
          _connection = state;
          _emit();
        },
        onDisconnected: (reason) => unawaited(_onRoomDisconnected(reason)),
        onDeviceError: (error, kind) {
          _fail(describeCallMediaProblem(error, kind));
          _syncRoom();
        },
      );

  void _syncRoom() {
    final room = _room;
    if (room == null) return;
    _participants = room.participants();
    // Người được mời đã vào phòng (nghe/nói được rồi) mà chưa có gói "đã nhận" của máy chủ: coi như đã bắt máy ngay — tắt nhạc chờ,
    // bắt đầu tính giờ. Gói thật của máy chủ (socket / nhịp tim) đến sau thay bản này.
    final current = _call;
    if (current != null && _phase == CallPhase.inCall) {
      final answered = callAnsweredByMedia(
        current,
        [for (final p in _participants) if (!p.isLocal) p.identity],
        me: me,
        now: _now(),
      );
      if (answered != null) _call = answered;
    }
    _activeSpeakers = room.activeSpeakers();
    _micOn = room.micEnabled;
    _cameraOn = room.cameraEnabled;
    _emit();
  }

  /// Mất kết nối hẳn với LiveKit: thử vào lại vài lần nếu cuộc gọi còn; bị mời ra / tự rời thì dừng.
  Future<void> _onRoomDisconnected(CallRoomExit reason) async {
    final call = _call;
    if (call == null || _phase == CallPhase.ended || reason == CallRoomExit.closed) return;
    if (reason == CallRoomExit.removed) {
      if (_phase == CallPhase.inCall) _endLocal(const CallEndedView(text: 'Bạn đã rời cuộc gọi.', reason: 'removed'), call);
      return;
    }
    if (_rejoining) return;
    _rejoining = true;
    _failFilesInFlight();
    _connection = CallConnection.reconnecting;
    _emit();
    try {
      for (final delay in _timings.rejoinDelays) {
        await Future<void>.delayed(delay);
        if (_disposed || _call?.callId != call.callId || _phase == CallPhase.ended) return;
        final heartbeat = await _api.heartbeat(call.callId);
        if (!heartbeat.ok || heartbeat.call!.isEnded) break;
        await _joinRoom(call, _joinChoice ?? const CallJoinMedia(micOn: false, cameraOn: false));
        if (_phase == CallPhase.inCall && _room != null) return;
      }
      if (_disposed || _phase == CallPhase.ended) return;
      _fail('Mất kết nối cuộc gọi.');
      unawaited(_api.end(call.callId));
      _endLocal(const CallEndedView(text: 'Mất kết nối cuộc gọi.', reason: 'lost'), call);
    } finally {
      _rejoining = false;
    }
  }

  void _startHeartbeat(String callId) {
    _heartbeatTimer?.cancel();
    final tick = _timings._tick;
    final perBeat = max(1, _timings.heartbeat.inMilliseconds ~/ max(1, tick.inMilliseconds));
    var ticks = 0;
    _heartbeatTimer = Timer.periodic(tick, (_) {
      ticks++;
      // Nhịp tim thường mỗi [CallTimings.heartbeat]; gọi đi chưa ai bắt máy thì hỏi mỗi nhịp ngắn (lưới an toàn khi lỡ `call.state`).
      if (ticks >= perBeat || callAwaitingAnswer(_call)) {
        ticks = 0;
        unawaited(_beat(callId));
      }
    });
  }

  /// Một nhịp tim (socket, hoặc REST khi socket chưa nối — xem `CallApiClient.heartbeat`). Máy chủ báo cuộc gọi không còn /
  /// mình không thuộc cuộc thì dọn; "chưa kết nối" thì bỏ qua, nhịp sau thử lại.
  Future<void> _beat(String callId) async {
    final ack = await _api.heartbeat(callId);
    final call = _call;
    if (!ack.ok && ack.error != 'unavailable' && call?.callId == callId && _phase == CallPhase.inCall) {
      _endLocal(const CallEndedView(text: 'Cuộc gọi đã kết thúc.', reason: 'hangup'), call!);
      return;
    }
    // Nhịp tim trả trạng thái thật: trong lúc socket đứt / vừa dựng lại có thể đã lỡ `call.state` (bên kia bắt máy, có người rời,
    // cuộc đã kết thúc). Chỉ áp khi MỚI hơn bản đang giữ — gói cũ không đè gói mới đã tới qua socket.
    final server = ack.ok ? ack.call : null;
    if (server != null && call != null && call.callId == callId && _call == call && callStateAdvances(call, server)) {
      onState(server);
    }
  }

  /// Socket realtime vừa nối lại giữa cuộc gọi: gửi nhịp tim NGAY (không chờ nhịp kế) để máy chủ gắn cuộc gọi vào socket mới
  /// trước khi hết thời gian chờ nối lại (30 giây).
  Future<void> heartbeatNow() async {
    final call = _call;
    if (call == null || (_phase != CallPhase.inCall && _phase != CallPhase.joining)) return;
    await _beat(call.callId);
  }

  void _cleanupRoom() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final room = _room;
    _room = null;
    room?.disconnect();
    _failFilesInFlight();
  }

  void _cleanup() {
    _cleanupRoom();
    _viaCallKit = false;
    _joinClock = null;
    _chatOpen = false;
    // Không lưu lịch sử: hết cuộc là mất hết (tin, tệp), cuộc sau bắt đầu trống.
    _clearChat();
    _micOn = false;
    _cameraOn = false;
    _activeSpeakers = const [];
    _pinned = null;
    _layout = CallLayout.grid;
  }

  void _rememberPrefs(CallPrefs prefs) {
    _prefs = prefs;
    _savePrefs?.call(prefs);
    _emit();
  }

  void _clearIncomingTimer() {
    _incomingTimer?.cancel();
    _incomingTimer = null;
  }

  void _fail(String message) {
    _error = message;
    _emit();
  }

  void _showNotice(String? message) {
    _noticeTimer?.cancel();
    _notice = message;
    _emit();
    if (message != null) {
      _noticeTimer = Timer(_timings.notice, () {
        _notice = null;
        _emit();
      });
    }
  }
}
