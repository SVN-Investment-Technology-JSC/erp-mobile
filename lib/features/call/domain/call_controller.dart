import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'call_accept_logic.dart';
import 'call_api.dart';
import 'call_audio_logic.dart';
import 'call_connect_logic.dart';
import 'call_files.dart';
import 'call_ringing_logic.dart';
import 'call_models.dart';
import 'call_state_merge.dart';
import 'call_room.dart';
import 'call_source.dart';
import 'call_telemetry.dart';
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
    this.meetingWaitRetry = const Duration(seconds: 5),
    this.acceptWait = const Duration(seconds: 12),
    this.answerPoll = const Duration(seconds: 3),
    this.signalTimeout = const Duration(seconds: 5),
    this.attemptTimeout = const Duration(seconds: 12),
    this.connectAttempts = 3,
    this.joinBudget = const Duration(seconds: 20),
    this.closeWait = const Duration(milliseconds: 1500),
    this.mediaWait = const Duration(seconds: 20),
    this.noMicGrace = kCallNoMicGrace,
    this.noAudioNotice = kCallNoAudioNotice,
    this.micPublishWait = const Duration(seconds: 10),
    this.retryDelay,
    this.incomingPoll = const Duration(seconds: 3),
    this.remoteGoneRecheck = const Duration(seconds: 3),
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

  /// Phòng họp của khách ERP Connect chưa có nhân viên (`not_started`): thử lại sau chừng này (web: 5 giây).
  final Duration meetingWaitRetry;

  /// Nhận cuộc gọi qua REST mà mạng chập chờn: thử lại tối đa chừng này rồi báo "Không kết nối được".
  final Duration acceptWait;

  /// Gọi đi mà chưa ai bắt máy: hỏi lại máy chủ dày cỡ này (thay vì nhịp tim thường) — lỡ gói `call.state` "đã nhận" qua socket thì
  /// tối đa chừng này giây là hết "Đang gọi..." và nhạc chờ. Không bao giờ thưa hơn [heartbeat].
  final Duration answerPoll;

  /// Một lần nối LiveKit mà quá chừng này vẫn chưa qua bước tín hiệu (websocket + máy chủ trả lời vào phòng — bình thường dưới
  /// 1–2 giây) thì huỷ và thử lại ngay: thường là kết nối TCP/TLS kẹt sau khi đổi mạng, không đáng chờ hết 10 giây của thư viện.
  /// Từ lần thử thứ hai hạn này gấp đôi (mạng chậm thật thì không huỷ mãi).
  final Duration signalTimeout;

  /// Hạn cả một lần nối (tín hiệu + ICE). ICE qua TURN/TCP khi mạng chặn UDP có thể mất vài giây nên hạn này rộng hơn.
  final Duration attemptTimeout;

  /// Số lần nối LiveKit tối đa cho một lần vào phòng (lần cuối xin thẻ mới).
  final int connectAttempts;

  /// Đã thử quá chừng này thì không mở thêm lần nối mới (người dùng không phải chờ vô hạn).
  final Duration joinBudget;

  /// Chờ phòng cũ dọn xong tối đa chừng này trước khi dựng phòng mới.
  final Duration closeWait;

  /// Cuộc gọi đôi: bên kia đã bắt máy (hoặc mình vừa vào phòng sau khi nhận) mà quá chừng này vẫn chưa có tiếng của họ thì báo
  /// "Không kết nối được" (cho gọi lại) thay vì để hai bên nói vào khoảng không.
  final Duration mediaWait;

  /// Xem [kCallNoMicGrace].
  final Duration noMicGrace;

  /// Cuộc gọi đôi: bên kia vào phòng chừng này mà vẫn chưa phát micro → hiện "Chưa nghe được tiếng của …" và chạy đồng hồ.
  final Duration noAudioNotice;

  /// Bắt đầu mở micro của mình chừng này mà micro chưa phát lên phòng → mốc `mic_failed timeout`.
  final Duration micPublishWait;

  /// Thử nghiệm: thay [callConnectRetryDelay].
  final Duration Function(int nextAttempt, Object? error)? retryDelay;

  /// Đang đổ chuông (hộp Nhận/Từ chối): hỏi máy chủ trạng thái cuộc mỗi chừng này. Máy chủ hiện KHÔNG phát `call.state` khi người
  /// gọi huỷ / thiết bị khác của mình nhận bằng REST → không hỏi thì máy này đổ chuông tới hết giờ. `Duration.zero` = tắt.
  final Duration incomingPoll;

  /// Cuộc gọi đôi: bên kia vừa rời phòng LiveKit → hỏi máy chủ ngay và hỏi lại sau chừng này (họ cúp bằng REST thì máy chủ hiện
  /// không phát `call.state`; không hỏi thì ngồi trong phòng trống tới nhịp tim kế, ~20 giây).
  final Duration remoteGoneRecheck;

  Duration get _tick => answerPoll < heartbeat ? answerPoll : heartbeat;
}

/// Một lần dựng phòng: sự kiện chỉ được xử lý khi đúng là phòng hiện tại; "mất phòng" chỉ tính sau khi phòng đã nối xong (lần
/// nối dở bị huỷ để thử lại không được kích hoạt vòng vào lại).
class _RoomSlot {
  CallRoom? room;
  bool ready = false;

  /// LiveKit đẩy kết nối này ra vì cùng danh tính vừa vào phòng ở nơi khác (thiết bị khác của mình) trong lúc đang nối.
  bool replaced = false;
  void Function()? onReplaced;
}

/// Kết quả một lần nối phòng.
class _ConnectOutcome {
  const _ConnectOutcome.ok()
      : ok = true,
        error = null;
  const _ConnectOutcome.failed(Object this.error) : ok = false;

  final bool ok;
  final Object? error;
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

/// Lý do ngắn của mốc `mic_failed`: `permission`, `busy`, `timeout`, `other` (không chứa thông điệp gốc).
String callMicFailReason(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('permission') || text.contains('notallowed') || text.contains('denied') || text.contains('not allowed')) return 'permission';
  if (text.contains('notreadable') || text.contains('in use') || text.contains('busy')) return 'busy';
  if (text.contains('timeout') || text.contains('timed out')) return 'timeout';
  return 'other';
}

const int _chatKeep = 300;

class CallController extends ChangeNotifier {
  CallController({
    required String me,
    required CallApi api,
    required CallRoom Function(CallRoomHandlers handlers) createRoom,
    String Function(String userId)? nameOf,
    DateTime Function()? now,
    CallTimings timings = const CallTimings(),
    CallPrefs prefs = const CallPrefs(),
    void Function(CallPrefs prefs)? savePrefs,
    bool customer = false,
    CallTelemetrySink? telemetry,
  })  : _home = CallSource(id: kCallHomeSourceId, me: me, api: api, customer: customer, telemetry: telemetry),
        _createRoom = createRoom,
        _nameOf = nameOf ?? ((id) => id),
        _now = now ?? DateTime.now,
        _timings = timings,
        _prefs = prefs,
        _savePrefs = savePrefs;

  /// Nguồn mặc định (phiên đang gắn) và nguồn của cuộc đang / vừa diễn ra ([CallSource]): mỗi cuộc gọi đi đúng máy chủ của nó (nội bộ, khách,
  /// cầu nối tài khoản ERP). Chỉ đổi khi rảnh, ở chỗ bắt đầu một cuộc (gọi đi, vào họp, có chuông, nhận từ thông báo).
  final CallSource _home;
  late CallSource _source = _home;

  String get _me => _source.me;
  CallApi get _api => _source.api;

  /// Mình trong cuộc đang diễn ra (rảnh: của phiên đang gắn).
  String get me => _view.me;

  /// Nguồn đang hiển thị: của cuộc đang diễn ra; rảnh thì nguồn mặc định.
  CallSource get source => _view;

  /// Nguồn mặc định của phiên.
  CallSource get homeSource => _home;

  /// Nguồn của cuộc gần nhất (kể cả lúc vừa xong): đo đạc / dọn dẹp của cuộc đó.
  CallSource get lastSource => _source;

  CallSource get _view => busy ? _source : _home;

  bool _enabledOf(CallSource s) => s.isHome ? _enabled : (s.config?.enabled ?? false);

  /// Chọn nguồn [next] cho cuộc sắp bắt đầu (chỉ gọi khi rảnh).
  void _use(CallSource? next) => _source = next ?? _home;

  /// Nguồn của sự kiện máy chủ có phải nguồn của cuộc đang theo dõi không (sự kiện nguồn khác bỏ qua).
  bool _fromCurrent(CallSource? source) => (source?.id ?? kCallHomeSourceId) == _source.id;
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

  /// Cuộc máy này đang vào (đã biết id) trong lúc [_call] chưa có / vừa bị dọn: nhận từ thông báo/CallKit, vào lại sau khi app bị
  /// tắt, vừa nhận xong và đang dựng phòng. Giữ cho [activeCallId] KHÔNG BAO GIỜ rỗng giữa chừng — rỗng một nhịp là
  /// `CallService` tắt màn CallKit vừa bấm Nghe (iOS cắt phiên âm thanh, cho app ngủ: máy khoá thì không có tiếng tới khi mở
  /// khoá vào app — bằng chứng prod 22/12).
  String? _joiningCallId;

  /// Lần nối LiveKit hiện tại (1 = lần đầu; > 1 = đang thử lại vì lần trước chậm/hỏng). 0 khi không nối.
  int _connectAttempt = 0;

  /// Cuộc gọi đôi: lúc đã "thông" (có tiếng/hình của bên kia) — mốc tính giờ.
  DateTime? _mediaLiveAt;

  /// Cuộc gọi đôi: lúc bắt đầu chờ tiếng của bên kia (họ bắt máy / mình vừa vào phòng sau khi nhận).
  DateTime? _awaitMediaSince;
  Timer? _mediaWaitTimer;
  Timer? _noMicTimer;

  /// Người khác đã nối xong phương tiện (ICE) từ lúc nào (identity viết thường).
  final Map<String, DateTime> _remoteConnectedSince = {};

  // ---- Cuộc gọi đôi: TIẾNG THẬT của bên kia (giao diện "Đang chờ tiếng…" / đồng hồ) và mốc đo đạc micro (một lần mỗi cuộc).

  /// Người khác vào phòng (theo tín hiệu) lúc nào (identity viết thường); [_remoteJoinedFirst] = người đầu tiên.
  final Map<String, DateTime> _remoteJoinedAt = {};
  DateTime? _remoteJoinedFirst;

  /// Lần đầu thật sự có tiếng của bên kia (nhận được gói tiếng), hoặc họ đã phát micro rồi tự tắt — mốc đồng hồ.
  DateTime? _heardAt;

  /// Bên kia vào phòng [CallTimings.noAudioNotice] mà vẫn chưa phát micro: hiện "Chưa nghe được tiếng của …", đồng hồ chạy từ đây.
  DateTime? _noAudioAt;
  Timer? _noAudioTimer;

  /// Mốc đo đạc đã ghi trong cuộc này (mỗi mốc tiếng/micro chỉ một lần).
  final Set<String> _markedOnce = {};
  DateTime? _micOpeningAt;
  Timer? _micPublishTimer;
  String _remoteCaller = '';
  String? _meetingCode;
  String? _meetingTitle;

  /// Cuộc đang vào được nhận từ màn hình cuộc gọi của hệ thống (iOS CallKit): âm thanh do CallKit bật/tắt.
  bool _viaCallKit = false;

  /// Đo thời gian từ lúc bấm nghe tới lúc có tiếng (nhật ký chẩn đoán).
  Stopwatch? _joinClock;

  /// Cuộc đến đã xử lý ở máy này (nhận / từ chối / tắt / kết thúc): danh sách `calls/ringing` đến muộn không được dựng lại hộp.
  final List<String> _resolvedIncoming = [];

  /// Lúc mỗi cuộc đến được xử lý: gói `call.incoming` lặp / đến muộn của cuộc vừa xử lý không đổ chuông lại (máy chủ sắp phát thêm
  /// sự kiện cho các thao tác REST — xử lý phải chịu được gói lặp).
  final Map<String, DateTime> _resolvedAt = {};

  Timer? _incomingPollTimer;
  bool _incomingPollBusy = false;

  /// Cuộc gọi đôi: lần đồng bộ phòng trước có người khác trong phòng không (để biết lúc bên kia vừa rời phòng).
  bool _remoteWasPresent = false;
  Timer? _remoteGoneTimer;

  /// Gọi khi một cuộc đến kết thúc mà mình không nhận (hết chuông / người gọi huỷ), để chống báo trùng với gói FCM `call.missed`.
  void Function(CallState call)? onMissedCall;

  /// Trạng thái máy chủ lấy được bằng cách HỎI (không qua socket) cho cuộc đang đổ chuông: `CallService` dùng để tắt màn CallKit với
  /// đúng lý do (nhỡ / đã nhận ở thiết bị khác) như khi nhận `call.state`.
  void Function(CallState state)? onServerState;

  /// Mốc đo đạc ([CallTelemetryStage]) — `CallService` gửi lên máy chủ. Không bao giờ được làm chậm cuộc gọi.
  void Function(String callId, String stage, {String? detail, DateTime? at})? onTelemetry;

  /// Có cuộc gọi đến mới hiện ra (hộp Nhận/Từ chối): `CallService` khởi động trước những gì có thể (làm mới phiên, hâm nóng kết
  /// nối) trong lúc đổ chuông.
  void Function(CallState call)? onIncomingShown;

  void _mark(String? callId, String stage, {String? detail, DateTime? at}) {
    if (callId == null || callId.isEmpty) return;
    try {
      onTelemetry?.call(callId, stage, detail: detail, at: at);
    } catch (_) {}
  }

  /// Mốc chỉ ghi MỘT lần mỗi cuộc (mốc micro / tiếng).
  void _markOnce(String? callId, String stage, {String? detail}) {
    if (callId == null || callId.isEmpty || !_markedOnce.add(stage)) return;
    _mark(callId, stage, detail: detail);
  }

  /// Cuộc gọi đôi đang ở trong phòng (không phải họp / nhóm): mới có giao diện "Đang chờ tiếng…" và mốc micro/tiếng.
  bool get _pairInCall {
    final call = _call;
    return call != null && _phase == CallPhase.inCall && !call.isMeeting && callIsPair(call);
  }

  bool get enabled => _enabledOf(_view);
  int get maxParticipants => _view.isHome ? _maxParticipants : (_view.config?.maxParticipants ?? kCallDefaultMaxParticipants);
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
    return _call?.callId ??
        _remoteCallId ??
        _joiningCallId ??
        (_phase == CallPhase.joining ? _acceptingCallId : null) ??
        _preview?.call?.callId;
  }

  /// Lần nối LiveKit đang chạy (1 = lần đầu, > 1 = đang thử lại); 0 khi không nối.
  int get connectAttempt => _connectAttempt;

  /// Giai đoạn theo tiếng thật (xem [CallMediaStage]): "Đang gọi…", "Đang kết nối…" (bên kia đã bắt máy / mình vừa nhận mà chưa
  /// có tiếng của họ) hay đã thông.
  CallMediaStage get mediaStage {
    final call = _call;
    if (_phase != CallPhase.inCall || call == null) return CallMediaStage.none;
    return callMediaStageOf(
      call,
      me: _me,
      mediaLive: _mediaLiveAt != null,
      remotePresent: _participants.any((p) => !p.isLocal),
    );
  }

  /// Mốc tính giờ hiển thị: cuộc gọi đôi tính từ lúc có tiếng của bên kia (không phải lúc máy chủ báo "đã nhận"); nhóm tính từ
  /// lúc có người bắt máy; họp tính từ lúc phòng mở. `null` = chưa tính giờ.
  DateTime? get talkStartedAt {
    final call = _call;
    if (call == null) return null;
    if (call.isMeeting) return DateTime.tryParse(call.startedAt)?.toLocal();
    // Cuộc gọi đôi: từ lúc có TIẾNG THẬT của bên kia; họ vào phòng lâu mà chưa có micro thì từ lúc báo "Chưa nghe được tiếng".
    // (Đã chạy đồng hồ theo nhánh "chưa có micro" rồi mới nghe được: giữ mốc cũ, đồng hồ không nhảy về 00:00.)
    if (callIsPair(call)) {
      final heard = _heardAt, noAudio = _noAudioAt;
      if (heard == null || noAudio == null) return heard ?? noAudio;
      return heard.isBefore(noAudio) ? heard : noAudio;
    }
    final answered = call.answeredAt;
    return answered == null ? null : DateTime.tryParse(answered)?.toLocal();
  }

  /// Cuộc gọi đôi, sau khi bên kia đã vào phòng: chờ tiếng thật ([CallAudioWait.waiting], "Đang chờ tiếng…", chưa tính giờ), đã có
  /// tiếng ([CallAudioWait.heard]) hay họ vào lâu mà chưa có micro ([CallAudioWait.noMic], "Chưa nghe được tiếng của …" + đồng hồ).
  CallAudioWait get audioWait {
    if (!_pairInCall) return CallAudioWait.none;
    if (_heardAt != null) return CallAudioWait.heard;
    if (_noAudioAt != null) return CallAudioWait.noMic;
    if (_remoteJoinedFirst != null) return CallAudioWait.waiting;
    return CallAudioWait.none;
  }

  /// Tên người bên kia trong cuộc gọi đôi (dòng "Chưa nghe được tiếng của …").
  String? get otherName {
    final call = _call;
    return call == null ? null : _otherName(call);
  }

  String get remoteCaller => _remoteCaller;
  String nameOf(String userId) => _nameOf(userId);

  /// Đang bận (đang xem trước / đang gọi / đang đổ chuông): khoá nút gọi.
  bool get busy => _phase != CallPhase.idle || _incoming != null;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _markResolved(String callId) {
    if (callId.isEmpty) return;
    _resolvedAt[callId] = _now();
    if (_resolvedAt.length > 30) _resolvedAt.remove(_resolvedAt.keys.first);
    if (_resolvedIncoming.contains(callId)) return;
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
  void beginStart(String conversationId, CallMedia media, String title, {bool group = false, CallSource? source}) {
    if (!_enabledOf(source ?? _home)) return _fail('Tính năng gọi chưa được bật cho công ty của bạn.');
    if (busy) return _fail('Bạn đang trong một cuộc gọi khác.');
    _use(source);
    _openPreview(
      CallPreviewIntent.start(conversationId: conversationId, media: media, title: title),
      // Gọi thoại không tự bật camera; loa ngoài mặc định cho gọi video và gọi nhóm, loa trong cho gọi thoại 1-1.
      _prefs.copyWith(cameraOn: media == CallMedia.video, speakerOn: callDefaultSpeakerOn(media: media, group: group)),
    );
  }

  /// Mở màn xem trước mic/camera để vào họp bằng link [code] (tên [title] chỉ để hiển thị).
  void beginMeeting(String code, String title, {CallSource? source}) {
    if (!_enabledOf(source ?? _home)) return _fail('Tính năng họp chưa được bật cho công ty của bạn.');
    if (busy) return _fail('Bạn đang trong một cuộc gọi khác.');
    _use(source);
    _openPreview(
      CallPreviewIntent.meeting(meetingCode: code, title: title),
      // Họp: micro theo lần trước, camera theo lần trước, loa ngoài.
      _prefs.copyWith(speakerOn: true),
    );
  }

  /// Đang xem trước / ở trong một cuộc họp bằng link.
  bool get isMeeting =>
      (_call?.isMeeting ?? false) ||
      (_preview?.isMeeting ?? false) ||
      (_preview?.call?.isMeeting ?? false) ||
      // Đang vào phòng họp (chưa có trạng thái phòng, vd. đang chờ nhân viên mở phòng).
      (_call == null && _phase == CallPhase.joining && _meetingCode != null);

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
  ///
  /// [via] / [tappedAt]: chỉ để đo đạc (nơi bấm Nghe: `in_app`, `callkit`, `notification`; giờ bấm thật do native ghi).
  Future<void> beginAccept({bool withPreview = false, bool viaCallKit = false, String via = 'in_app', DateTime? tappedAt}) async {
    final incoming = _incoming;
    if (incoming == null || _phase != CallPhase.idle) return;
    _viaCallKit = viaCallKit;
    _joinClock = Stopwatch()..start();
    _clearIncomingTimer();
    _incoming = null;
    _markResolved(incoming.call.callId);
    _mark(incoming.call.callId, CallTelemetryStage.answerTapped, detail: withPreview ? '$via preview' : via, at: tappedAt);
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
    String via = 'notification',
    DateTime? tappedAt,
    CallSource? source,
  }) async {
    if (callId.isEmpty || _disposed) return;
    final incoming = _incoming;
    if (incoming != null) {
      // Socket đã báo cuộc gọi này: dùng luôn hộp đang hiện.
      if (incoming.call.callId == callId && _phase == CallPhase.idle) {
        await beginAccept(withPreview: withPreview, viaCallKit: viaCallKit, via: via, tappedAt: tappedAt);
      }
      return;
    }
    if (_phase != CallPhase.idle) return;
    _use(source);
    _phase = CallPhase.joining;
    _remoteCallId = callId;
    _joiningCallId = callId;
    _remoteCaller = callerName;
    _viaCallKit = viaCallKit;
    _joinClock = Stopwatch()..start();
    _call = null;
    _error = null;
    _ended = null;
    _emit();
    _mark(callId, CallTelemetryStage.answerTapped, detail: withPreview ? '$via preview' : via, at: tappedAt);
    bool stale() => _disposed || _remoteCallId != callId || _phase != CallPhase.joining || _call != null;

    if (!withPreview) {
      final rest = await _acceptViaRest(callId);
      if (stale()) {
        // Người dùng đã bấm huỷ trong lúc đang nhận: máy chủ có thể đã tính là nhận → rời luôn.
        if (rest.ack.ok && !_disposed && _call == null) unawaited(_api.end(callId));
        return;
      }
      if (!rest.unsupported) {
        if (!rest.ack.ok) {
          _remoteCallId = null;
          // Đã nhận ở thiết bị khác của mình (409): rời êm — KHÔNG gửi end/decline (sẽ giết cả cuộc đang nói ở thiết bị kia).
          _showRemoteEnded(callAcceptFailureText(rest.ack), reason: _acceptEndReason(rest.ack));
          return;
        }
        final call = rest.ack.call!;
        // Giữ id cuộc đang vào tới khi [_enterCall] gắn trạng thái máy chủ (không có nhịp nào [activeCallId] rỗng).
        _joiningCallId = call.callId;
        _remoteCallId = null;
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
    final mine = call?.statusOf(_me);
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
  Future<bool> resumeActive(String callId, {CallSource? source}) async {
    if (_disposed || callId.isEmpty || _phase != CallPhase.idle || _incoming != null) return false;
    _use(source);
    final ack = await _api.heartbeat(callId);
    final call = ack.ok ? ack.call : null;
    if (_disposed || _phase != CallPhase.idle || _incoming != null) return false;
    if (call == null || call.isEnded || call.statusOf(_me) != 'joined') return false;
    _joinClock = Stopwatch()..start();
    _viaCallKit = false;
    _phase = CallPhase.joining;
    _joiningCallId = callId;
    _error = null;
    _ended = null;
    _emit();
    _mark(callId, CallTelemetryStage.reconnecting, detail: 'app_restart');
    await _enterCall(call, _prefs.copyWith(cameraOn: false, speakerOn: _defaultSpeakerFor(call)));
    return true;
  }

  /// Nhận qua REST, thử lại khi mạng chập chờn (tối đa [CallTimings.acceptWait]).
  Future<CallAcceptResult> _acceptViaRest(String callId) async {
    final clock = Stopwatch()..start();
    var tries = 1;
    var result = await _api.acceptWithToken(callId);
    while (!_disposed && result.retryable && clock.elapsed < _timings.acceptWait) {
      await Future<void>.delayed(_timings.remoteRetryDelay);
      if (_disposed) break;
      tries++;
      result = await _api.acceptWithToken(callId);
    }
    if (result.ack.ok) {
      _mark(callId, CallTelemetryStage.acceptOk, detail: 'ms=${clock.elapsedMilliseconds} tries=$tries');
    } else if (!result.unsupported) {
      _mark(callId, CallTelemetryStage.connectFailed, detail: 'accept ${result.ack.error ?? 'error'} tries=$tries');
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
        if (call.callId == callId && !call.isEnded && call.statusOf(_me) == 'invited') return call;
      }
    } catch (_) {}
    return null;
  }

  /// Đã nhận xong (máy chủ trả trạng thái): lưu lựa chọn và vào phòng ngay.
  Future<void> _enterCall(CallState call, CallPrefs choice, {CallTokenResponse? token}) async {
    // Gắn cuộc gọi TRƯỚC mọi lần báo thay đổi: trước đây `_clearChat()` báo thay đổi lúc `_call` còn rỗng → `activeCallId` rỗng
    // một nhịp → `CallService` tắt màn CallKit vừa bấm Nghe (iOS cắt tiếng, cho app ngủ; máy khoá: LiveKit đứng tới khi mở khoá).
    _joiningCallId = call.callId;
    _call = call;
    _prefs = choice;
    _savePrefs?.call(choice);
    _preview = null;
    _meetingCode = null;
    _meetingTitle = null;
    _clearChat();
    _isHost = call.hostId.toLowerCase() == _me.toLowerCase();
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

  void _showRemoteEnded(String text, {String reason = 'hangup'}) {
    _phase = CallPhase.ended;
    _ended = CallEndedView(text: text, reason: reason);
    _call = null;
    _joiningCallId = null;
    _connection = CallConnection.disconnected;
    _emit();
  }

  /// Lý do kết thúc khi nhận thất bại: đã nhận ở thiết bị khác của mình → [kCallEndAnsweredElsewhere] (CallKit kết thúc với lý do
  /// "trả lời ở nơi khác"), còn lại như cũ.
  String _acceptEndReason(CallAck ack) => ack.error == kCallAnsweredElsewhere ? kCallEndAnsweredElsewhere : 'hangup';

  /// Bỏ cuộc nhận từ thông báo khi còn đang kết nối: coi như từ chối.
  void _cancelRemoteAccept() {
    final callId = _remoteCallId;
    if (callId == null) return;
    _remoteCallId = null;
    _joiningCallId = null;
    _phase = CallPhase.idle;
    _emit();
    _mark(callId, CallTelemetryStage.endedLocal, detail: 'cancel_while_connecting');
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
    _joiningCallId = null;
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
    _joiningCallId = intent.isAccept ? intent.call?.callId : null;
    _connectAttempt = 0;
    _error = null;
    _ended = null;
    // Gắn cuộc họp TRƯỚC khi báo thay đổi: màn "đang vào / đang chờ nhân viên" biết đây là cuộc họp ([isMeeting]).
    if (intent.isMeeting) {
      _meetingCode = intent.meetingCode;
      _meetingTitle = intent.title;
    } else {
      _meetingCode = null;
      _meetingTitle = null;
    }
    _emit();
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
    // Người dùng đã thôi chờ phòng họp (bấm Rời lúc "Đang chờ nhân viên vào phòng…"): màn đã đóng.
    if (!ack.ok && ack.error == 'cancelled' && intent.isMeeting) return;
    if (!ack.ok) {
      _joiningCallId = null;
      // Gọi đi mà máy bận: hiện màn "máy bận" như điện thoại (máy chủ đã ghi thẻ cuộc gọi và báo nhỡ cho người bận), không tắt lặng lẽ.
      if (!intent.isMeeting && !intent.isAccept && ack.error == 'busy') {
        _phase = CallPhase.ended;
        _ended = CallEndedView(text: ack.message.isNotEmpty ? ack.message : 'Người nhận đang bận.', reason: 'busy');
        _call = null;
        _connection = CallConnection.disconnected;
        _emit();
        return;
      }
      // Nhận mà cuộc gọi đã kết thúc / đã được nhận ở thiết bị khác của mình: hiện màn "đã kết thúc" rõ ràng thay vì đóng lặng lẽ
      // (không gửi end/decline).
      if (intent.isAccept && callAcceptGone(ack)) {
        _showRemoteEnded(callAcceptFailureText(ack), reason: _acceptEndReason(ack));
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
    // Gắn cuộc gọi trước khi báo thay đổi (không có nhịp nào [activeCallId] rỗng giữa chừng).
    _joiningCallId = ack.call!.callId;
    _call = ack.call;
    _clearChat();
    _isHost = ack.call!.hostId.toLowerCase() == _me.toLowerCase();
    _pinned = null;
    _emit();
    _joinChoice = choice.toJoin(callKit: intent.isAccept && _viaCallKit);
    await _joinRoom(ack.call!, _joinChoice!, token: token);
  }

  /// Vào họp bằng socket: app vừa mở thì socket thường chưa nối, thử lại tối đa [CallTimings.remoteConnectWait] (~12 giây)
  /// trước khi báo mất mạng.
  Future<CallAck> _joinMeetingWhenConnected(String code) async {
    final clock = Stopwatch()..start();
    _joinCancelled = false;
    var ack = await _api.joinMeeting(code);
    while (!_disposed && !_joinCancelled && !ack.ok) {
      if (ack.error == 'not_started') {
        // Phòng họp của khách ERP Connect chưa có nhân viên: chờ ("Đang chờ nhân viên vào phòng…") rồi thử lại tới khi vào được / người dùng rời.
        if (!_waitingForHost) {
          _waitingForHost = true;
          _emit();
        }
        await Future<void>.delayed(_timings.meetingWaitRetry);
      } else if (ack.error == 'unavailable' && clock.elapsed < _timings.meetingConnectWait) {
        await Future<void>.delayed(_timings.remoteRetryDelay);
      } else {
        break;
      }
      if (_disposed || _joinCancelled) break;
      ack = await _api.joinMeeting(code);
    }
    if (_waitingForHost) {
      _waitingForHost = false;
      _emit();
    }
    if (_joinCancelled) {
      // Vào được đúng lúc người dùng thôi chờ: rời ngay để máy chủ không giữ mình trong phòng.
      if (ack.ok) unawaited(_api.end(ack.call!.callId));
      return const CallAck.fail('cancelled', '');
    }
    return ack;
  }

  /// Đang chờ nhân viên mở phòng họp (khách ERP Connect vào trước giờ / trước nhân viên).
  bool get waitingForHost => _waitingForHost;
  bool _waitingForHost = false;
  bool _joinCancelled = false;

  /// Vào phòng LiveKit của [call] — lần đầu (sau khi nhận / gọi đi) hoặc vào lại giữa cuộc ([rejoin]).
  ///
  /// Mỗi lần nối có hạn riêng ([_connectOnce]): chưa qua bước tín hiệu sau [CallTimings.signalTimeout], chưa xong sau
  /// [CallTimings.attemptTimeout], hoặc lỗi → huỷ phòng đó (CHỜ nó dọn xong để không tắt phiên âm thanh của phòng mới) và thử lại
  /// ngay, tối đa [CallTimings.connectAttempts] lần trong [CallTimings.joinBudget] (thẻ bị từ chối / lần cuối thì xin thẻ mới).
  /// Màn hình hiện "Đang kết nối…" (từ lần 2: "Mạng chậm, đang thử lại…") suốt lúc này, không treo 10–20 giây trong im lặng.
  ///
  /// Lần đầu hỏng hết → kết thúc cuộc gọi ở máy này với màn "Không nối được…" (có nút Gọi lại). [rejoin] hỏng → trả `false`, KHÔNG
  /// kết thúc (vòng vào lại tự quyết). Trả `true` nếu đã vào phòng.
  Future<bool> _joinRoom(CallState call, CallJoinMedia media, {CallTokenResponse? token, bool rejoin = false}) async {
    final callId = call.callId;
    bool stale() => _disposed || _call?.callId != callId || _phase == CallPhase.ended || _phase == CallPhase.idle;
    await _releaseRoom();
    if (stale()) return false;
    final clock = _joinClock;
    final tokenAt = clock?.elapsedMilliseconds;
    var ticket = token;
    if (ticket != null) {
      _mark(callId, CallTelemetryStage.tokenOk, detail: 'with_accept');
    } else {
      ticket = await _fetchToken(call, abortOnError: !rejoin);
      if (ticket == null || stale()) return false;
    }
    final roomAt = clock?.elapsedMilliseconds;
    final budget = Stopwatch()..start();
    final attempts = max(1, _timings.connectAttempts);
    Object? lastError;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      if (attempt > 1) {
        final wait = (_timings.retryDelay ?? callConnectRetryDelay)(attempt, lastError);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        if (stale()) return false;
        if (callConnectNeedsNewToken(lastError, nextAttempt: attempt)) {
          final fresh = await _fetchToken(call, abortOnError: false, retry: true);
          if (stale()) return false;
          if (fresh != null) ticket = fresh;
        }
      }
      _connectAttempt = attempt;
      _emit();
      final slot = _RoomSlot();
      final room = _createRoom(_roomHandlers(slot));
      slot.room = room;
      _room = room;
      _mark(callId, CallTelemetryStage.roomConnecting, detail: 'attempt=$attempt${media.callKit ? ' callkit' : ''}${rejoin ? ' rejoin' : ''}');
      final started = Stopwatch()..start();
      final outcome = await _connectOnce(room, slot, ticket!, media, attempt: attempt);
      if (stale() || !identical(_room, room)) {
        // Cuộc đã kết thúc / bị thay trong lúc nối: phòng này thôi (dọn lại cho chắc, gọi lặp không sao).
        if (identical(_room, room)) _room = null;
        unawaited(room.disconnect().catchError((Object _) {}));
        return false;
      }
      if (slot.replaced && !_staleAttemptMayInterfere) {
        // Thiết bị khác của chính mình vừa vào phòng (cùng danh tính) trong lúc máy này đang nối: rời êm, KHÔNG thử lại (đẩy qua đẩy
        // lại) và KHÔNG gửi end (sẽ giết cả cuộc đang nói ở thiết bị kia).
        _room = null;
        unawaited(room.disconnect().catchError((Object _) {}));
        _connectAttempt = 0;
        _leaveQuietly(call);
        return false;
      }
      if (outcome.ok) {
        slot.ready = true;
        _connectAttempt = 0;
        if (clock != null) {
          debugPrint('[Call] join $callId: accept ${tokenAt}ms, token ${roomAt}ms, room ${clock.elapsedMilliseconds}ms'
              ' (attempt $attempt)${token != null ? ' (REST accept+token)' : ''}${media.callKit ? ' [CallKit]' : ''}');
          _joinClock = null;
        }
        _phase = CallPhase.inCall;
        _connection = CallConnection.connected;
        _emit();
        _mark(callId, CallTelemetryStage.roomConnected,
            detail: 'ms=${started.elapsedMilliseconds} attempt=$attempt${clock != null ? ' since_answer_ms=${clock.elapsedMilliseconds}' : ''}');
        _syncRoom();
        _startHeartbeat(callId);
        _checkMediaWait();
        return true;
      }
      lastError = outcome.error;
      _room = null;
      final more = attempt < attempts && budget.elapsed < _timings.joinBudget;
      final code = callConnectFailureCode(lastError);
      debugPrint('[Call] connect $callId attempt $attempt failed: $code after ${started.elapsedMilliseconds}ms${more ? ' → retry' : ''}');
      if (more) _mark(callId, CallTelemetryStage.connectRetry, detail: '$code attempt=$attempt ms=${started.elapsedMilliseconds}');
      await _closeRoom(room);
      if (!more) break;
    }
    _connectAttempt = 0;
    _mark(callId, CallTelemetryStage.connectFailed, detail: '${callConnectFailureCode(lastError)}${rejoin ? ' rejoin' : ''}');
    if (!rejoin && !stale()) await _abortJoin(call, 'Không nối được tới máy chủ cuộc gọi. Kiểm tra mạng rồi gọi lại.');
    return false;
  }

  /// Xin thẻ vào phòng. Lỗi: [abortOnError] → kết thúc cuộc ở máy này với câu của máy chủ; không thì trả `null` (giữ thẻ cũ).
  Future<CallTokenResponse?> _fetchToken(CallState call, {required bool abortOnError, bool retry = false}) async {
    try {
      final ticket = await _api.token(call.callId);
      _mark(call.callId, CallTelemetryStage.tokenOk, detail: retry ? 'refresh' : 'fetch');
      return ticket;
    } catch (error) {
      if (!abortOnError) return null;
      _mark(call.callId, CallTelemetryStage.connectFailed, detail: 'token');
      if (!_disposed && _call?.callId == call.callId && _phase != CallPhase.ended) {
        await _abortJoin(call, error is CallApiException ? error.message : 'Không vào được phòng cuộc gọi.');
      }
      return null;
    }
  }

  /// Một lần nối [room], có hạn: qua bước tín hiệu trong [CallTimings.signalTimeout] và xong hẳn trong
  /// [CallTimings.attemptTimeout]. Lỗi của lần nối bị bỏ dở vẫn được bắt (không thành lỗi không ai xử lý).
  Future<_ConnectOutcome> _connectOnce(
    CallRoom room,
    _RoomSlot slot,
    CallTokenResponse ticket,
    CallJoinMedia media, {
    int attempt = 1,
  }) {
    final done = Completer<_ConnectOutcome>();
    var settled = false;
    var abandoned = false;
    void finish(_ConnectOutcome outcome) {
      if (done.isCompleted) return;
      if (!settled && !room.signalConnected) {
        // Bỏ một lần nối còn kẹt ở bước tín hiệu: websocket của nó có thể vẫn nối được MUỘN (không huỷ được kết nối đang mở dở) và
        // vào phòng bằng cùng danh tính → máy chủ đẩy phiên đang tốt ra. Nhớ lại để coi lần "bị đẩy" đó là mất phòng (vào lại).
        // Đã qua bước tín hiệu thì không có "vào muộn" (rời phòng là sạch).
        abandoned = true;
        _staleAttempts++;
      }
      done.complete(outcome);
    }

    // Bị đẩy ra vì cùng danh tính vào phòng ở nơi khác trong lúc nối: dừng ngay, không chờ hết hạn.
    slot.onReplaced = () => finish(const _ConnectOutcome.failed(CallRoomConnectException.failed));

    Future<void> connecting;
    try {
      connecting = room.connect(ticket.url, ticket.token, media);
    } catch (error) {
      connecting = Future<void>.error(error);
    }
    unawaited(connecting
        .then(
          (_) {
            settled = true;
            finish(const _ConnectOutcome.ok());
          },
          onError: (Object error) {
            settled = true;
            finish(_ConnectOutcome.failed(error));
          },
        )
        .whenComplete(() {
          if (!abandoned) return;
          _staleAttempts = max(0, _staleAttempts - 1);
          _staleSettledAt = _now();
        }));
    // Lần đầu huỷ sớm (thường là kết nối TCP/TLS kẹt sau khi đổi mạng); các lần sau kiên nhẫn hơn (gấp đôi) — mạng chậm thật mà
    // bước tín hiệu lần nào cũng quá 5 giây thì không được huỷ mãi.
    final signalWait = attempt <= 1 ? _timings.signalTimeout : _timings.signalTimeout * 2;
    final signalTimer = Timer(signalWait, () {
      if (!room.signalConnected) finish(const _ConnectOutcome.failed('signal_timeout'));
    });
    final totalTimer = Timer(_timings.attemptTimeout, () => finish(const _ConnectOutcome.failed(CallRoomConnectException.timeout)));
    return done.future.whenComplete(() {
      signalTimer.cancel();
      totalTimer.cancel();
    });
  }

  /// Dọn phòng hiện tại (nếu có) và CHỜ nó dọn xong (tối đa [CallTimings.closeWait]) trước khi dựng phòng mới.
  Future<void> _releaseRoom() async {
    final old = _room;
    _room = null;
    if (old == null) return;
    _failFilesInFlight();
    await _closeRoom(old);
  }

  Future<void> _closeRoom(CallRoom room) async {
    try {
      await room.disconnect().timeout(_timings.closeWait);
    } catch (_) {
      // Quá giờ / lỗi khi dọn: phòng vẫn tự dọn tiếp ở nền.
    }
  }

  /// Cuộc đang diễn ra trên THIẾT BỊ KHÁC của chính mình (LiveKit đẩy máy này ra vì cùng danh tính): rời êm ở máy này — KHÔNG
  /// gửi `end`/`decline` (gửi là kết thúc cả cuộc đang nói ở thiết bị kia).
  void _leaveQuietly(CallState call) {
    _mark(call.callId, CallTelemetryStage.endedLocal, detail: kCallEndAnsweredElsewhere);
    _endLocal(const CallEndedView(text: 'Cuộc gọi đang diễn ra trên thiết bị khác của bạn.', reason: kCallEndAnsweredElsewhere), call);
  }

  /// Không vào được phòng: rời cuộc ở máy chủ và hiện màn "đã kết thúc" có nút Gọi lại.
  Future<void> _abortJoin(CallState call, String message) async {
    unawaited(_api.end(call.callId));
    _mark(call.callId, CallTelemetryStage.endedLocal, detail: kCallEndConnectFailed);
    _endLocal(CallEndedView(text: message, reason: kCallEndConnectFailed), call);
  }

  /* ------------------------------------------------------------ sự kiện từ máy chủ */

  void onIncoming(CallIncoming message, {CallSource? source}) {
    final call = message.call;
    if (_phase != CallPhase.idle || _incoming != null) return;
    _use(source);
    if (call.initiatorId.toLowerCase() == _me.toLowerCase() || call.isEnded) return;
    if (call.statusOf(_me) != null && call.statusOf(_me) != 'invited') return;
    // Gói `call.incoming` lặp / đến muộn của cuộc máy này vừa xử lý (nhận, từ chối, tắt, hết chuông): không đổ chuông lại.
    final resolved = _resolvedAt[call.callId];
    if (resolved != null && _now().difference(resolved) < kCallRingTimeout + _timings.incomingGrace) return;
    _incoming = CallIncomingView(call: call, ringTimeout: message.ringTimeout, receivedAt: _now(), ringOn: message.ringOn);
    _notice = null;
    _emit();
    _mark(call.callId, CallTelemetryStage.incomingShown);
    try {
      onIncomingShown?.call(call);
    } catch (_) {}
    _clearIncomingTimer();
    // Lưới an toàn khi KHÔNG có `call.state` kết thúc từ máy chủ (socket rớt / bị ngắt đúng lúc hết chuông): hết chuông + [incomingGrace]
    // thì tắt chuông ở máy này và báo nhỡ như khi máy chủ báo hết giờ. `call.state` đến muộn sau đó không báo lại (cuộc đã xử lý).
    _incomingTimer = Timer(message.ringTimeout + _timings.incomingGrace, () {
      final current = _incoming;
      if (_disposed || current == null || current.call.callId != call.callId) return;
      _clearIncomingTimer();
      _incoming = null;
      _markResolved(call.callId);
      _emit();
      _mark(call.callId, CallTelemetryStage.endedLocal, detail: 'ring_timeout');
      final seen = current.call;
      _showNotice('Cuộc gọi ${seen.media.label} nhỡ từ ${_nameOf(seen.initiatorId)}.');
      onMissedCall?.call(seen);
    });
    // Hỏi máy chủ trong lúc đổ chuông: người gọi huỷ / thiết bị khác của mình nhận hay từ chối bằng REST thì máy chủ hiện KHÔNG
    // phát `call.state` — không hỏi thì máy này đổ chuông tới hết giờ.
    if (_timings.incomingPoll > Duration.zero) {
      _incomingPollTimer = Timer.periodic(_timings.incomingPoll, (_) => unawaited(_pollIncoming(call.callId)));
    }
  }

  /// Một lần hỏi trạng thái cuộc đang đổ chuông (nhịp tim — đường đã dùng cho cuộc "được mời"). Chỉ áp câu trả lời chắc chắn:
  /// cuộc đã kết thúc, hoặc mình đã nhận / từ chối ở thiết bị khác; lỗi mạng thì bỏ qua (chuông vẫn kêu).
  Future<void> _pollIncoming(String callId) async {
    if (_incomingPollBusy || _disposed || _incoming?.call.callId != callId) return;
    _incomingPollBusy = true;
    try {
      final ack = await _api.heartbeat(callId);
      if (_disposed || _incoming?.call.callId != callId) return;
      final state = ack.ok ? ack.call : null;
      if (state != null && state.callId == callId) {
        try {
          onServerState?.call(state);
        } catch (_) {}
        onState(state);
      } else if (!ack.ok && (ack.error == 'not_found' || ack.error == 'ended')) {
        _clearIncomingTimer();
        _incoming = null;
        _markResolved(callId);
        _emit();
      }
    } finally {
      _incomingPollBusy = false;
    }
  }

  /// Nhặt cuộc gọi đang đổ chuông do máy chủ báo (`calls/ringing`) mà socket/push đã lỡ: dựng hộp Nhận/Từ chối như
  /// `call.incoming`, với thời gian chuông còn lại. Chỉ khi đang rảnh; bỏ qua cuộc đã xử lý ở máy này và các cuộc trong
  /// [skip]. Trả cuộc được nhặt (hoặc `null`).
  CallIncoming? adoptRinging(List<CallIncoming> items, {Set<String> skip = const {}, CallSource? source}) {
    if (_disposed || _phase != CallPhase.idle || _incoming != null) return null;
    final picked = pickRingingCall(items, me: (source ?? _home).me, skip: {...skip, ..._resolvedIncoming});
    if (picked == null) return null;
    onIncoming(picked, source: source);
    return _incoming?.call.callId == picked.call.callId ? picked : null;
  }

  void onState(CallState call, {CallSource? source}) {
    // Sự kiện của nguồn khác (vd. cuộc nội bộ khi đang ở cuộc cầu nối): không phải cuộc mình đang theo dõi.
    if (!_fromCurrent(source)) return;
    final mine = call.statusOf(_me);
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
    // Gói cũ / lặp ghi mình còn "được mời" sau khi máy này đã nhận (REST trả về trước, socket đến sau): bỏ — không lùi trạng thái.
    if (callStateRegressesMe(_call!, call, me: _me)) return;
    _call = call;
    _isHost = call.hostId.toLowerCase() == _me.toLowerCase();
    _emit();
    if (call.isEnded) return _finish(call);
    if (mine == 'left' || mine == 'declined' || mine == 'missed') {
      _endLocal(const CallEndedView(text: 'Bạn đã rời cuộc gọi.', reason: 'removed'), call);
      return;
    }
    // Bên kia vừa bắt máy: bắt đầu chờ tiếng của họ ("Đang kết nối…", hẹn giờ "Không kết nối được").
    _checkMediaWait();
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
    // Cuộc gọi đôi chưa từng có tiếng của bên kia (nối không được): không ghi thời lượng "đã nói" (máy chủ tính từ lúc bấm Nghe).
    final neverConnected = callIsPair(call) && _mediaLiveAt == null;
    final duration = answered != null && endedAt != null && !neverConnected ? endedAt.difference(answered) : Duration.zero;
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
      case kCallEndJoinTimeout:
        // Máy chủ: đã bắt máy mà không vào được phòng trong hạn (~20 giây).
        final outgoing = call.initiatorId.toLowerCase() == _me.toLowerCase();
        text = callJoinTimeoutText(outgoing: outgoing, otherName: outgoing ? _otherName(call) : null);
      default:
        text = duration > Duration.zero ? 'Cuộc gọi đã kết thúc · ${formatCallDuration(duration)}' : 'Cuộc gọi đã kết thúc.';
    }
    _endLocal(CallEndedView(text: text, reason: call.endReason), call);
  }

  /// Tên người kia trong cuộc gọi đôi (bỏ qua tên chưa tra được).
  String? _otherName(CallState call) {
    String? other;
    for (final p in call.participants) {
      if (p.userId.toLowerCase() == _me.toLowerCase()) continue;
      final name = _nameOf(p.userId).trim();
      if (name.isNotEmpty && name != p.userId && name != 'Người dùng') other = name;
    }
    return other;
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

  /// Từ màn "đã kết thúc" (không kết nối được): gọi lại [conversationId] ngay trên cùng màn hình — chuyển thẳng sang màn xem trước,
  /// không đóng rồi mở lại màn cuộc gọi. `false` nếu không gọi lại được (đã báo lỗi, màn đóng như thường).
  bool restartAfterEnded(String conversationId, CallMedia media, String title, {bool group = false}) {
    if (_phase != CallPhase.ended || _incoming != null) return false;
    _phase = CallPhase.idle;
    _ended = null;
    _call = null;
    // Gọi lại đúng nguồn của cuộc vừa xong (cuộc cầu nối gọi lại qua cầu nối).
    beginStart(conversationId, media, title, group: group, source: _source);
    if (_phase != CallPhase.preview) _emit();
    return _phase == CallPhase.preview;
  }

  /* ------------------------------------------------------------ thao tác trong cuộc gọi */

  Future<void> decline() async {
    final incoming = _incoming;
    if (incoming == null) return;
    _clearIncomingTimer();
    _incoming = null;
    _markResolved(incoming.call.callId);
    _emit();
    _mark(incoming.call.callId, CallTelemetryStage.endedLocal, detail: 'decline');
    await _api.decline(incoming.call.callId);
  }

  /// Rời cuộc gọi (khi chưa ai nhận thì là "huỷ"). Rời NGAY ở máy mình (tắt tiếng, đóng phòng tức thì như điện thoại) rồi mới báo
  /// máy chủ ở nền — mạng kém không làm nút Kết thúc "đơ" vài giây.
  Future<void> hangup() async {
    if (_call == null && isConnectingRemote) return _cancelRemoteAccept();
    final call = _call;
    if (call == null) {
      // Đang chờ vào phòng họp (chưa có cuộc): thôi chờ, đóng màn.
      if (_phase == CallPhase.joining) {
        _joinCancelled = true;
        _waitingForHost = false;
        _joiningCallId = null;
        _phase = CallPhase.idle;
        _emit();
      }
      return;
    }
    _mark(call.callId, CallTelemetryStage.endedLocal, detail: 'hangup ${_phase.name} ${mediaStage.name}');
    if (_phase == CallPhase.joining) {
      // Chưa vào xong phòng: rời luôn ở máy mình.
      unawaited(_api.end(call.callId));
      _endLocal(const CallEndedView(text: 'Cuộc gọi đã kết thúc.', reason: 'hangup'), call);
      return;
    }
    if (_phase == CallPhase.ended) return;
    _endLocal(CallEndedView(text: _hangupSummary(call), reason: 'hangup'), call);
    await _api.end(call.callId);
  }

  /// Câu tóm tắt khi chính mình rời: gọi đôi có thời lượng nói chuyện (tính từ lúc có tiếng của bên kia), nhóm / họp → "đã rời".
  String _hangupSummary(CallState call) {
    final others = call.participants.where((p) => p.userId.toLowerCase() != _me.toLowerCase() && p.status == 'joined').length;
    if (others > 1 || call.isMeeting || !callIsPair(call)) return 'Bạn đã rời cuộc gọi.';
    final talked = talkStartedAt;
    if (talked == null) return 'Cuộc gọi đã kết thúc.';
    return 'Cuộc gọi đã kết thúc · ${formatCallDuration(_now().difference(talked))}';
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

  /// "👥 Thêm người" của cuộc gọi ERP Connect: mời nhân viên [userIds] và/hoặc khách của hội thoại [customerIds] (cuộc thành cuộc nhóm).
  Future<bool> addConnectPeople({List<String> userIds = const [], List<String> customerIds = const []}) async {
    final call = _call;
    if (call == null || (userIds.isEmpty && customerIds.isEmpty)) return false;
    final ack = await _api.addPeople(call.callId, userIds: userIds, customerIds: customerIds);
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
    final message = CallChatMessage(id: _newId(), from: _me, text: body, at: _now().toUtc().toIso8601String());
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
      final id = '$_me:$messageId';
      final type = callFileTypeOf(name, file.mimeType);
      _pushChat(
        CallChatMessage(id: id, from: _me, text: '', at: _now().toUtc().toIso8601String(), file: CallChatFile(id: id, name: name, size: file.size, type: type)),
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
    if (_phase != CallPhase.inCall || call == null || incoming.from.toLowerCase() == _me.toLowerCase()) return false;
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

  /// Bộ xử lý sự kiện cho MỘT lần dựng phòng ([slot]): phòng đã bị thay (lần nối dở bị huỷ để thử lại, phòng cũ dọn muộn) thì
  /// mọi sự kiện của nó bị bỏ; "mất phòng" / "đang nối lại" chỉ tính sau khi phòng đã nối xong.
  CallRoomHandlers _roomHandlers(_RoomSlot slot) {
    bool current() => !_disposed && slot.room != null && identical(slot.room, _room);
    return CallRoomHandlers(
      onChange: () {
        if (current()) _syncRoom();
      },
      onChat: (message) {
        if (!current() || message.from.toLowerCase() == _me.toLowerCase()) return;
        // Chỉ tin chữ: tệp chỉ đi qua byte stream, tin trên kênh chat không được tự khai có tệp.
        _pushChat(CallChatMessage(id: message.id, from: message.from, text: message.text, at: message.at), unread: true);
      },
      onFileStart: (file) => current() && _acceptIncomingFile(file),
      onMicOpening: () {
        if (current()) _onMicOpening();
      },
      onFileProgress: (id, progress) {
        if (current() && _chatFiles[id]?.status == CallFileStatus.receiving) _updateFile(id, (s) => s.copyWith(progress: progress));
      },
      onFileDone: (id, bytes) {
        if (current()) _finishIncomingFile(id, bytes);
      },
      onFileFailed: (id) {
        if (current() && _chatFiles[id]?.status == CallFileStatus.receiving) {
          _updateFile(id, (s) => s.copyWith(status: CallFileStatus.failed));
        }
      },
      onConnection: (state) {
        if (current() && slot.ready) _onRoomConnection(state);
      },
      onDisconnected: (reason) {
        if (!current()) return;
        if (!slot.ready) {
          // Đang nối mà bị đẩy ra vì cùng danh tính: báo vòng nối dừng ngay (thiết bị khác của mình đang ở trong cuộc).
          if (reason == CallRoomExit.replaced) {
            slot.replaced = true;
            slot.onReplaced?.call();
          }
          return;
        }
        // "Tài khoản vào ở nơi khác" ngay sau khi vừa bỏ một lần nối dở: chính lần nối cũ đó vừa nối muộn và đẩy phiên này ra —
        // vào lại (đẩy nó ra) thay vì kết thúc cuộc gọi.
        final staleKick = reason == CallRoomExit.replaced && _staleAttemptMayInterfere;
        unawaited(_onRoomDisconnected(staleKick ? CallRoomExit.lost : reason));
      },
      onDeviceError: (error, kind) {
        if (!current()) return;
        final call = _call;
        if (kind == 'mic' && call != null && !call.isMeeting && callIsPair(call)) {
          _markOnce(call.callId, CallTelemetryStage.micFailed, detail: callMicFailReason(error));
          _micPublishTimer?.cancel();
          _micPublishTimer = null;
        }
        _fail(describeCallMediaProblem(error, kind));
        _syncRoom();
      },
    );
  }

  /// Phòng đang tự nối lại (đổi wifi ↔ 4G, mất sóng) / đã nối lại: hiện "Đang kết nối lại…"; nối lại xong thì áp lại loa và micro
  /// (không để mất tiếng / sai loa sau khi nối lại).
  void _onRoomConnection(CallConnection state) {
    final previous = _connection;
    _connection = state;
    _emit();
    final callId = _call?.callId;
    if (state == CallConnection.reconnecting && previous != CallConnection.reconnecting) {
      _micBeforeReconnect = _room?.micEnabled ?? _micOn;
      _mark(callId, CallTelemetryStage.reconnecting, detail: 'livekit');
    } else if (state == CallConnection.connected && previous == CallConnection.reconnecting) {
      _mark(callId, CallTelemetryStage.reconnected, detail: 'livekit');
      final wantMic = _micBeforeReconnect ?? false;
      _micBeforeReconnect = null;
      final room = _room;
      if (room != null) unawaited(_restoreMedia(room, mic: wantMic));
    }
  }

  /// Micro đang bật ngay trước khi phòng bắt đầu tự nối lại (để trả đúng trạng thái đó sau khi nối lại).
  bool? _micBeforeReconnect;

  /// Số lần nối đã bị bỏ dở mà chưa ngã ngũ, và lúc lần cuối ngã ngũ (xem [_connectOnce]).
  int _staleAttempts = 0;
  DateTime? _staleSettledAt;

  /// Một lần nối bị bỏ dở có thể vừa nối muộn (hoặc mới ngã ngũ trong vài giây) — lần "bị đẩy ra vì cùng tài khoản" lúc này là do nó.
  bool get _staleAttemptMayInterfere {
    if (_staleAttempts > 0) return true;
    final at = _staleSettledAt;
    return at != null && _now().difference(at) < const Duration(seconds: 5);
  }

  /// Sau khi phòng nối lại: áp lại đường loa của người dùng; micro đang bật trước khi mất mạng mà nay mất thì bật lại (đúng trạng
  /// thái cũ — micro đã tắt, kể cả bị chủ phòng tắt, thì giữ tắt).
  Future<void> _restoreMedia(CallRoom room, {required bool mic}) async {
    await _applyAudio(room);
    if (!identical(_room, room) || _phase != CallPhase.inCall) return;
    if (mic && !room.micEnabled) {
      try {
        await room.setMic(true);
      } catch (error) {
        _fail(describeCallMediaProblem(error, 'mic'));
      }
    }
    if (identical(_room, room)) _syncRoom();
  }

  void _syncRoom() {
    final room = _room;
    if (room == null) return;
    _participants = room.participants();
    _checkLocalMic();
    // Người được mời đã vào phòng (nghe/nói được rồi) mà chưa có gói "đã nhận" của máy chủ: coi như đã bắt máy ngay — tắt nhạc chờ.
    // Gói thật của máy chủ (socket / nhịp tim) đến sau thay bản này. Giờ nói chuyện chỉ tính khi đã có tiếng ([_updateMediaLive]).
    final current = _call;
    if (current != null && _phase == CallPhase.inCall) {
      final answered = callAnsweredByMedia(
        current,
        [for (final p in _participants) if (!p.isLocal) p.identity],
        me: _me,
        now: _now(),
      );
      if (answered != null) _call = answered;
      _updateAudio();
      _updateMediaLive();
      // Cuộc gọi đôi: bên kia vừa rời phòng LiveKit → hỏi máy chủ ngay (họ cúp bằng REST thì máy chủ hiện không phát `call.state`;
      // không hỏi thì ngồi trong phòng trống tới nhịp tim kế). Họ chỉ rớt mạng thì máy chủ vẫn báo cuộc còn → không làm gì.
      final remoteNow = _participants.any((p) => !p.isLocal);
      if (_remoteWasPresent && !remoteNow && !current.isMeeting && callIsPair(current)) _checkRemoteGone(current.callId);
      _remoteWasPresent = remoteNow;
    }
    _activeSpeakers = room.activeSpeakers();
    _micOn = room.micEnabled;
    _cameraOn = room.cameraEnabled;
    _emit();
  }

  /* ------------------------------------------------------------ tiếng thật của bên kia */

  /// Đã "thông" với bên kia chưa ([callRemoteMediaReady]): thông thì bắt đầu tính giờ; chưa thì giữ "Đang kết nối…", hẹn giờ xét
  /// lại (người nối xong mà không phát micro) và hẹn giờ báo "Không kết nối được" ([_checkMediaWait]).
  void _updateMediaLive() {
    final call = _call;
    if (call == null || _phase != CallPhase.inCall || call.isMeeting || _mediaLiveAt != null) return;
    final now = _now();
    for (final p in _participants) {
      if (!p.isLocal && p.mediaConnected) _remoteConnectedSince.putIfAbsent(p.identity.toLowerCase(), () => now);
    }
    if (callRemoteMediaReady(_participants, connectedSince: _remoteConnectedSince, now: now, noMicGrace: _timings.noMicGrace)) {
      _mediaLiveAt = now;
      _mediaWaitTimer?.cancel();
      _mediaWaitTimer = null;
      _noMicTimer?.cancel();
      _noMicTimer = null;
      final since = _awaitMediaSince;
      // `heard`: đã có tiếng (hoặc hình) thật của bên kia; `no_mic`: thông theo nhánh "nối xong mà không phát micro" (chưa có tiếng).
      final kind = callRemoteMediaReady(_participants, connectedSince: const {}, now: now, noMicGrace: _timings.noMicGrace) ? 'heard' : 'no_mic';
      _mark(call.callId, CallTelemetryStage.remoteAudio, detail: since == null ? kind : 'wait_ms=${now.difference(since).inMilliseconds} $kind');
      return;
    }
    final recheck = callNoMicRecheckIn(_participants, connectedSince: _remoteConnectedSince, now: now, noMicGrace: _timings.noMicGrace);
    if (recheck != null && _noMicTimer == null) {
      _noMicTimer = Timer(recheck + const Duration(milliseconds: 20), () {
        _noMicTimer = null;
        _syncRoom();
      });
    }
    _checkMediaWait();
  }

  /// Cuộc gọi đôi: theo dõi micro của mình (`mic_published`) và tiếng thật của bên kia (`remote_mic`, `audio_heard`, giao diện "Đang chờ
  /// tiếng…" → đồng hồ, nhánh [CallTimings.noAudioNotice]). Không đụng việc nối / thử lại / kết thúc (vẫn theo [_updateMediaLive]).
  void _updateAudio() {
    if (!_pairInCall) return;
    final call = _call!;
    final now = _now();
    for (final p in _participants) {
      if (p.isLocal) continue;
      final id = p.identity.toLowerCase();
      final joined = _remoteJoinedAt.putIfAbsent(id, () => now);
      _remoteJoinedFirst ??= joined;
      if (p.micPublished && p.audioReceiving) {
        _markOnce(call.callId, CallTelemetryStage.remoteMic, detail: 'ms=${now.difference(joined).inMilliseconds}');
      }
      if (p.audioHeard) _markOnce(call.callId, CallTelemetryStage.audioHeard);
    }
    if (_heardAt == null && callRemoteAudioHeard(_participants)) {
      _heardAt = now;
      _noAudioTimer?.cancel();
      _noAudioTimer = null;
    }
    final first = _remoteJoinedFirst;
    if (_heardAt != null || _noAudioAt != null || first == null) return;
    if (_participants.any((p) => !p.isLocal && p.micPublished)) {
      // Họ đã phát micro (tiếng đang về): chờ tiếng thật, không báo "chưa nghe được".
      _noAudioTimer?.cancel();
      _noAudioTimer = null;
      return;
    }
    final due = first.add(_timings.noAudioNotice);
    if (!now.isBefore(due)) {
      _noAudioAt = now;
      return;
    }
    _noAudioTimer ??= Timer(due.difference(now) + const Duration(milliseconds: 20), () {
      _noAudioTimer = null;
      if (_disposed) return;
      _syncRoom();
    });
  }

  /// Micro của mình đã phát lên phòng (LocalTrackPublished): `mic_published ms=<từ mic_opening>`.
  void _checkLocalMic() {
    final call = _call;
    final opening = _micOpeningAt;
    if (call == null || opening == null || _markedOnce.contains(CallTelemetryStage.micPublished)) return;
    if (!_participants.any((p) => p.isLocal && p.micPublished)) return;
    _markOnce(call.callId, CallTelemetryStage.micPublished, detail: 'ms=${_now().difference(opening).inMilliseconds}');
    _micPublishTimer?.cancel();
    _micPublishTimer = null;
  }

  /// Phòng báo bắt đầu mở micro của mình (lần đầu trong cuộc: `mic_opening`); quá [CallTimings.micPublishWait] mà chưa phát lên phòng
  /// thì `mic_failed timeout`.
  void _onMicOpening() {
    if (_phase != CallPhase.inCall && _phase != CallPhase.joining) return;
    final call = _call;
    if (call == null || call.isMeeting || !callIsPair(call) || _micOpeningAt != null) return;
    _micOpeningAt = _now();
    _markOnce(call.callId, CallTelemetryStage.micOpening);
    _micPublishTimer = Timer(_timings.micPublishWait, () {
      _micPublishTimer = null;
      if (_disposed || _markedOnce.contains(CallTelemetryStage.micPublished)) return;
      _markOnce(call.callId, CallTelemetryStage.micFailed, detail: 'timeout');
    });
  }

  /// Cuộc gọi đôi: từ lúc bên kia bắt máy (mình gọi đi) / mình vào phòng (mình nhận) mà chưa có tiếng của họ → hẹn giờ
  /// [CallTimings.mediaWait]; quá giờ thì báo "Không kết nối được" (cho gọi lại).
  void _checkMediaWait() {
    final call = _call;
    if (call == null || _phase != CallPhase.inCall || _mediaLiveAt != null || call.isMeeting || !callIsPair(call)) return;
    if (call.initiatorId.toLowerCase() == _me.toLowerCase() && call.answeredAt == null) return; // bên kia còn đổ chuông
    if (_awaitMediaSince != null) return;
    _awaitMediaSince = _now();
    _mediaWaitTimer?.cancel();
    _mediaWaitTimer = Timer(_timings.mediaWait, _onMediaWaitExpired);
  }

  void _onMediaWaitExpired() {
    _mediaWaitTimer = null;
    final call = _call;
    if (_disposed || call == null || _phase != CallPhase.inCall || _mediaLiveAt != null || call.isMeeting || !callIsPair(call)) return;
    // Phòng đang tự nối lại (mất sóng đúng lúc này): chờ thêm, vòng nối lại tự kết thúc cuộc nếu không được.
    if (_connection == CallConnection.reconnecting || _rejoining) {
      _mediaWaitTimer = Timer(_timings.mediaWait ~/ 2, _onMediaWaitExpired);
      return;
    }
    final other = _otherName(call);
    _mark(call.callId, CallTelemetryStage.connectFailed, detail: 'no_media wait_ms=${_timings.mediaWait.inMilliseconds}');
    _mark(call.callId, CallTelemetryStage.endedLocal, detail: kCallEndNoMedia);
    unawaited(_api.end(call.callId));
    _endLocal(
      CallEndedView(
        text: other != null
            ? 'Không kết nối được với $other: chưa nghe được tiếng của hai bên. Kiểm tra mạng rồi gọi lại.'
            : 'Không kết nối được: chưa nghe được tiếng của hai bên. Kiểm tra mạng rồi gọi lại.',
        reason: kCallEndNoMedia,
      ),
      call,
    );
  }

  void _resetMedia() {
    _remoteJoinedAt.clear();
    _remoteJoinedFirst = null;
    _heardAt = null;
    _noAudioAt = null;
    _noAudioTimer?.cancel();
    _noAudioTimer = null;
    _markedOnce.clear();
    _micOpeningAt = null;
    _micPublishTimer?.cancel();
    _micPublishTimer = null;
    _mediaLiveAt = null;
    _awaitMediaSince = null;
    _mediaWaitTimer?.cancel();
    _mediaWaitTimer = null;
    _noMicTimer?.cancel();
    _noMicTimer = null;
    _remoteConnectedSince.clear();
    _remoteWasPresent = false;
    _remoteGoneTimer?.cancel();
    _remoteGoneTimer = null;
  }

  /// Bên kia vừa rời phòng: hỏi máy chủ ngay và hỏi lại một lần sau [CallTimings.remoteGoneRecheck] (máy chủ có thể chưa kịp ghi
  /// việc họ cúp). Cuộc đã kết thúc thì nhịp tim tự dọn ([_beat] → [onState]).
  void _checkRemoteGone(String callId) {
    unawaited(_beat(callId));
    _remoteGoneTimer?.cancel();
    _remoteGoneTimer = Timer(_timings.remoteGoneRecheck, () {
      _remoteGoneTimer = null;
      if (_disposed || _call?.callId != callId || _phase != CallPhase.inCall) return;
      if (_participants.any((p) => !p.isLocal)) return;
      unawaited(_beat(callId));
    });
  }

  /// Lựa chọn vào lại phòng giữa cuộc: theo lựa chọn HIỆN TẠI của người dùng (đã tắt micro thì vẫn tắt), giữ chế độ CallKit.
  CallJoinMedia _rejoinMedia() => _prefs.toJoin(callKit: _joinChoice?.callKit ?? _viaCallKit);

  /// Mất phòng LiveKit hẳn (thư viện đã tự nối lại mà không được): vào lại vài lần nếu cuộc gọi còn — mỗi lần có hạn và tự thử lại
  /// ([_joinRoom]); một lần hỏng KHÔNG kết thúc cuộc. Bị mời ra / tự rời / tài khoản vào ở máy khác thì dừng.
  Future<void> _onRoomDisconnected(CallRoomExit reason) async {
    final call = _call;
    if (call == null || _phase == CallPhase.ended || reason == CallRoomExit.closed) return;
    if (reason == CallRoomExit.replaced) {
      // Thiết bị khác của chính mình vừa vào phòng: rời êm, KHÔNG gửi end (sẽ giết cả cuộc đang nói ở thiết bị kia).
      if (_phase == CallPhase.inCall) _leaveQuietly(call);
      return;
    }
    if (reason == CallRoomExit.removed) {
      if (_phase == CallPhase.inCall) {
        _mark(call.callId, CallTelemetryStage.endedLocal, detail: reason.name);
        _endLocal(const CallEndedView(text: 'Bạn đã rời cuộc gọi.', reason: 'removed'), call);
      }
      return;
    }
    if (_rejoining) return;
    _rejoining = true;
    _failFilesInFlight();
    _connection = CallConnection.reconnecting;
    _emit();
    _mark(call.callId, CallTelemetryStage.reconnecting, detail: 'room_lost');
    bool gone() => _disposed || _call?.callId != call.callId || _phase == CallPhase.ended || _phase == CallPhase.idle;
    try {
      for (final delay in _timings.rejoinDelays) {
        await Future<void>.delayed(delay);
        if (gone()) return;
        final heartbeat = await _api.heartbeat(call.callId);
        if (gone()) return;
        final server = heartbeat.ok ? heartbeat.call : null;
        if (server != null && server.isEnded) {
          _finish(server);
          return;
        }
        // Máy chủ báo mình không còn trong cuộc (không tìm thấy / không thuộc / đã bị cho rời): thôi vào lại.
        if (!heartbeat.ok && heartbeat.error != 'unavailable') break;
        if (server != null && server.statusOf(_me) != null && server.statusOf(_me) != 'joined') break;
        // Còn trong cuộc, hoặc chưa hỏi được máy chủ (mất mạng): vẫn thử vào lại phòng (mỗi lần có hạn, không treo).
        if (await _joinRoom(_call ?? call, _rejoinMedia(), rejoin: true)) {
          _mark(call.callId, CallTelemetryStage.reconnected, detail: 'rejoin');
          return;
        }
        if (gone()) return;
        _connection = CallConnection.reconnecting;
        _emit();
      }
      if (gone()) return;
      unawaited(_api.end(call.callId));
      _mark(call.callId, CallTelemetryStage.endedLocal, detail: kCallEndLost);
      _endLocal(const CallEndedView(text: 'Mất kết nối cuộc gọi. Kiểm tra mạng rồi gọi lại.', reason: kCallEndLost), call);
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
      _mark(callId, CallTelemetryStage.endedLocal, detail: 'server_gone ${ack.error ?? ''}');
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
    if (room != null) unawaited(room.disconnect().catchError((Object _) {}));
    _failFilesInFlight();
  }

  void _cleanup() {
    _cleanupRoom();
    _resetMedia();
    _connectAttempt = 0;
    _joiningCallId = null;
    _micBeforeReconnect = null;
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
    _incomingPollTimer?.cancel();
    _incomingPollTimer = null;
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
