// API phiên âm thanh cho CallKit của livekit_client (externalCallSystem, setEngineAvailability) còn gắn nhãn thử nghiệm;
// phiên bản được ghim cứng 2.13.2 trong pubspec nên không đổi ngầm.
// ignore_for_file: experimental_member_use
import 'dart:async' hide TimeoutException;
import 'dart:async' as dart_async show TimeoutException;
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '../domain/call_accept_logic.dart';
import '../domain/call_files.dart';
import '../domain/call_audio_logic.dart';
import '../domain/call_models.dart';
import '../domain/call_room.dart';
import 'call_warmup.dart';

/// Cài đặt thật của [CallRoom] bằng `livekit_client` — bản Dart của `call-room-livekit.ts` (web). Cùng giao thức với web:
/// tin chữ qua `publishData` topic `ep.call.chat` (JSON `CallChatMessage`), tệp qua byte stream topic `ep.call.file` có thuộc
/// tính `mid` = id tin, khai `totalSize`, tên và loại nội dung — nên điện thoại và trình duyệt gửi/nhận tệp của nhau được.

/// Trần bitrate giống web: camera ~1,2 Mb/s.
const int kCallVideoMaxBitrate = 1200000;

/// Lọc tiếng cho gọi thoại: khử vọng, lọc ồn, tự cân âm lượng (như web / Zalo).
const AudioCaptureOptions kCallAudioCapture = AudioCaptureOptions(echoCancellation: true, noiseSuppression: true, autoGainControl: true);

/// Gửi tiếng: DTX (im lặng thì không gửi gói) + RED (gói dư phòng mất gói khi mạng kém) — tiếng liền mạch hơn khi đổi mạng.
const AudioPublishOptions kCallAudioPublish = AudioPublishOptions(dtx: true, red: true);

/// Mẩu tệp ghi một lần (LiveKit tự cắt tiếp theo kích thước gói).
const int _sendSliceBytes = 64 * 1024;
const double _progressStep = 0.02;
final RegExp _safeMessageId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

class LiveKitCallRoom implements CallRoom {
  LiveKitCallRoom(this._handlers)
      : _room = Room(
          roomOptions: const RoomOptions(
            // Chỉ nhận hình vừa cỡ ô hiển thị và chỉ gửi lớp có người xem: tiết kiệm băng thông máy chủ.
            adaptiveStream: true,
            dynacast: true,
            defaultCameraCaptureOptions: CameraCaptureOptions(params: VideoParametersPresets.h540_169),
            defaultAudioCaptureOptions: kCallAudioCapture,
            defaultVideoPublishOptions: VideoPublishOptions(
              simulcast: true,
              videoEncoding: VideoEncoding(maxBitrate: kCallVideoMaxBitrate, maxFramerate: 24),
              videoSimulcastLayers: [VideoParametersPresets.h180_169, VideoParametersPresets.h360_169],
            ),
            defaultAudioPublishOptions: kCallAudioPublish,
          ),
        ) {
    _listener = _room.createListener();
    void change(_) => _handlers.onChange();
    _listener
      ..on<ParticipantConnectedEvent>(change)
      ..on<ParticipantDisconnectedEvent>(change)
      // Người kia nối xong phương tiện (ICE): để bộ điều khiển biết họ đã "thông" dù chưa phát micro.
      ..on<ParticipantStateUpdatedEvent>(change)
      ..on<TrackMutedEvent>(change)
      ..on<TrackUnmutedEvent>(change)
      ..on<TrackPublishedEvent>(change)
      ..on<TrackUnpublishedEvent>(change)
      ..on<LocalTrackPublishedEvent>(change)
      ..on<LocalTrackUnpublishedEvent>(change)
      ..on<TrackSubscribedEvent>((event) {
        // Đang "Tắt loa" thì tiếng của người vào sau cũng phải bị tắt.
        final track = event.track;
        if (_outputMuted && track is RemoteAudioTrack) unawaited(track.disable().then((_) {}, onError: (Object _) {}));
        if (track is RemoteAudioTrack) _watchAudioFlow(event.participant.identity, track);
        _handlers.onChange();
      })
      ..on<TrackUnsubscribedEvent>((event) {
        if (event.track is RemoteAudioTrack) _stopAudioFlow(event.participant.identity);
        _handlers.onChange();
      })
      ..on<ParticipantNameUpdatedEvent>(change)
      ..on<ParticipantConnectionQualityUpdatedEvent>(change)
      ..on<ActiveSpeakersChangedEvent>((event) {
        _speakers = event.speakers.map((p) => p.identity).toList();
        _handlers.onChange();
      })
      ..on<DataReceivedEvent>((event) {
        if (event.topic != kCallChatTopic) return;
        try {
          final message = CallChatMessage.fromWire(jsonDecode(utf8.decode(event.data)), sender: event.participant?.identity);
          if (message != null) _handlers.onChat(message);
        } catch (_) {
          // Tin lạ trên kênh dữ liệu: bỏ qua.
        }
      })
      // Nối lại kiểu "resume" (đổi mạng: ICE restart) chỉ phát RoomResumingEvent, không phát RoomReconnectingEvent: cũng phải hiện
      // "Đang kết nối lại…" (trước đây giao diện vẫn chạy giờ bình thường trong lúc mất tiếng).
      ..on<RoomReconnectingEvent>((_) => _handlers.onConnection(CallConnection.reconnecting))
      ..on<RoomResumingEvent>((_) => _handlers.onConnection(CallConnection.reconnecting))
      ..on<RoomAttemptReconnectEvent>((_) => _handlers.onConnection(CallConnection.reconnecting))
      ..on<RoomReconnectedEvent>((_) {
        _handlers.onConnection(CallConnection.connected);
        _handlers.onChange();
      })
      ..on<RoomDisconnectedEvent>((event) {
        if (_closing) return;
        _handlers.onDisconnected(callRoomExitOf(event.reason));
      });
    _room.registerByteStreamHandler(kCallFileTopic, (reader, identity) => unawaited(_receiveFile(reader, identity)));
  }

  final CallRoomHandlers _handlers;
  final Room _room;
  late final EventsListener<RoomEvent> _listener;
  List<String> _speakers = const [];
  bool _closing = false;
  Future<void>? _teardown;
  bool _outputMuted = false;
  bool _callKit = false;

  /// Lựa chọn loa gần nhất (để áp lại sau khi phiên âm thanh bị phòng cũ tắt nhầm).
  bool? _lastSpeaker;
  CallAudioRoute? _lastPick;

  /// Lần thiết lập phiên âm thanh gần nhất (phòng mới khi vào lại): phòng cũ dọn muộn không được trả phiên đè lên phòng mới.
  static int _audioEpoch = 0;
  int _epoch = 0;

  /// Phòng mới nhất đã bắt đầu nối (để phòng cũ dọn muộn biết phải bật lại phiên âm thanh cho nó, xem [disconnect]).
  static LiveKitCallRoom? _newest;

  static bool get _ios => !kIsWeb && Platform.isIOS;

  /// Phiên âm thanh iOS: nhận từ CallKit thì CallKit bật/tắt phiên (LiveKit chỉ cấu hình, không tự bật) và động cơ âm thanh
  /// chỉ chạy trong khoảng `didActivate`…`didDeactivate` (native `AppDelegate` mở/khoá). Gọi trong app thì LiveKit tự lo và
  /// động cơ luôn được chạy. Thiết lập TRƯỚC khi nối phòng.
  static Future<void> _prepareAudioSession({required bool callKit}) async {
    if (!_ios) return;
    try {
      if (callKit) {
        await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.externalCallSystem);
      } else {
        await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.automatic);
        await AudioManager.instance.setEngineAvailability(AudioEngineAvailability.defaultAvailability);
      }
    } catch (e) {
      debugPrint('[Call] prepare audio session (callKit=$callKit) failed: $e');
    }
  }

  /// Hết cuộc gọi qua CallKit: trả phiên âm thanh về LiveKit tự quản cho cuộc gọi trong app sau.
  static Future<void> _releaseCallKitAudio() async {
    if (!_ios) return;
    try {
      await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.automatic);
      await AudioManager.instance.setEngineAvailability(AudioEngineAvailability.defaultAvailability);
    } catch (e) {
      debugPrint('[Call] release CallKit audio failed: $e');
    }
  }

  LocalParticipant? get _local => _room.localParticipant;

  @override
  bool get signalConnected => _room.localParticipant != null;

  @override
  Future<void> connect(String url, String token, CallJoinMedia media) async {
    _callKit = media.callKit;
    _epoch = ++_audioEpoch;
    _newest = this;
    // Nhớ địa chỉ máy chủ cuộc gọi: lần sau, lúc đang đổ chuông, hâm nóng trước DNS/TLS tới đây (xem CallWarmup).
    CallWarmup.rememberLiveKitUrl(url);
    await _prepareAudioSession(callKit: media.callKit);
    // Loa đặt TRƯỚC khi nối: gọi thoại không bị "phụt" ra loa ngoài một nhịp rồi mới về loa trong.
    await setSpeaker(media.speakerOn).catchError((Object _) {});
    if (_closing) throw const CallRoomConnectException(CallRoomConnectException.failed);
    try {
      await _room.connect(url, token, connectOptions: const ConnectOptions(autoSubscribe: true));
    } catch (error) {
      // Không đưa lỗi gốc lên trên: thông điệp của thư viện có thể chứa địa chỉ kèm thẻ vào phòng.
      final kind = callConnectErrorKind(error);
      debugPrint('[Call] LiveKit connect failed: $kind (${error.runtimeType})');
      if (_closing) unawaited(_settleAbandoned(connected: false));
      throw CallRoomConnectException(kind);
    }
    // Lần nối này đã bị bỏ (chậm quá, bộ điều khiển đã thử lại bằng phòng khác) mà nay mới nối xong: rời ngay, không mở
    // micro/camera trên phòng đang dọn.
    if (_closing) {
      unawaited(_settleAbandoned(connected: true));
      return;
    }
    final pick = media.audioPick;
    if (pick != null) await routeAudio(pick).catchError((Object _) {});
    if (media.outputMuted) await setOutputMuted(true).catchError((Object _) {});
    // Micro mở SAU khi đã vào phòng (phiên âm thanh đã ở chế độ cuộc gọi, đã chọn đường loa), bằng đường chuẩn
    // `setMicrophoneEnabled` — đúng như bản chạy tốt trước 17/12. Bản 17/12 mở micro riêng SONG SONG với nối phòng cho
    // nhanh; từ đó cuộc họp bị vọng/hú. Mic/camera có thể thất bại (bị từ chối quyền, thiết bị bận): vẫn vào phòng được,
    // giao diện báo lý do.
    if (media.micOn) {
      await setMic(true).catchError((Object error) => _handlers.onDeviceError(error, 'mic'));
    }
    if (media.cameraOn) {
      await setCamera(true, frontCamera: media.frontCamera).catchError((Object error) => _handlers.onDeviceError(error, 'camera'));
    }
    _handlers.onChange();
  }

  /// Rời và dọn phòng (gọi nhiều lần trả cùng một lần dọn). Xong khi đã dọn xong.
  ///
  /// Android: LiveKit KHÔNG đếm tham chiếu phiên âm thanh — dọn một phòng là tắt chế độ cuộc gọi (MODE_IN_COMMUNICATION, tiêu
  /// điểm âm thanh, đường loa) của cả app. Phòng cũ dọn muộn trong lúc phòng mới (vào lại / thử lại) đang chạy thì bật lại
  /// phiên cho phòng mới, nếu không phòng mới mất khử vọng phần cứng và sai loa.
  @override
  Future<void> disconnect() => _teardown ??= _close();

  Future<void> _close() async {
    _closing = true;
    for (final t in _flowPolls.values) {
      t.cancel();
    }
    _flowPolls.clear();
    try {
      _room.unregisterByteStreamHandler(kCallFileTopic);
    } catch (_) {}
    try {
      await _room.disconnect();
    } catch (e) {
      debugPrint('[Call] disconnect: ${e.runtimeType}');
    }
    try {
      await _listener.dispose();
      await _room.dispose();
    } catch (e) {
      debugPrint('[Call] dispose: ${e.runtimeType}');
    }
    if (_callKit && _epoch == _audioEpoch) await _releaseCallKitAudio();
    final newest = _newest;
    if (identical(newest, this)) {
      _newest = null;
    } else if (newest != null && !newest._closing && !kIsWeb && Platform.isAndroid) {
      await newest._reassertAndroidAudio();
    }
  }

  /// Lần nối đã bị bỏ (bộ điều khiển đã thử lại bằng phòng khác) nay mới ngã ngũ:
  /// - nối được muộn → rời ngay (gửi rời phòng, đóng websocket) để không còn "bóng" cùng tài khoản trong phòng;
  /// - nối hỏng → thư viện vừa tắt phiên âm thanh Android trong `finally` của nó.
  /// Cả hai trường hợp đều có thể đã tắt phiên âm thanh của phòng mới nhất → bật lại cho nó.
  Future<void> _settleAbandoned({required bool connected}) async {
    if (connected) {
      try {
        await _room.disconnect();
      } catch (e) {
        debugPrint('[Call] leave abandoned room: ${e.runtimeType}');
      }
    }
    final newest = _newest;
    if (newest != null && !identical(newest, this) && !newest._closing && !kIsWeb && Platform.isAndroid) {
      await newest._reassertAndroidAudio();
    }
  }

  /// Bật lại phiên âm thanh Android cho phòng này (sau khi phòng cũ dọn muộn đã tắt nó) rồi áp lại đường loa đã chọn.
  Future<void> _reassertAndroidAudio() async {
    try {
      // Đổi qua lại chế độ quản lý để LiveKit áp lại cấu hình phiên (cấu hình + bật lại AudioSwitch) — API công khai duy nhất làm
      // được việc này; Android không có phiên kiểu iOS nên không ảnh hưởng gì khác.
      await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.manual);
      await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.automatic);
      final speaker = _lastSpeaker;
      if (speaker != null) await setSpeaker(speaker);
      final pick = _lastPick;
      if (pick != null) await routeAudio(pick);
      if (_outputMuted) await setOutputMuted(true);
      debugPrint('[Call] Android audio session re-applied after an old room teardown');
    } catch (e) {
      debugPrint('[Call] re-apply Android audio failed: ${e.runtimeType}');
    }
  }

  /// Người khác đã THẬT SỰ nhận được gói tiếng (identity): đo bằng thống kê thu của track tiếng ngay sau khi nhận track, tới lần đầu
  /// có gói (track nhận rồi mà gói tiếng tới chậm vài giây — bằng chứng cuộc 17031500, 29/12). Chỉ đọc thống kê, không đổi âm thanh.
  final Set<String> _audioFlowing = {};
  final Map<String, Timer> _flowPolls = {};

  void _watchAudioFlow(String identity, RemoteAudioTrack track) {
    if (_audioFlowing.contains(identity) || _flowPolls.containsKey(identity) || _closing) return;
    var tries = 0;
    var busy = false;
    _flowPolls[identity] = Timer.periodic(const Duration(milliseconds: 300), (timer) async {
      if (busy) return;
      busy = true;
      try {
        tries++;
        var readable = true;
        var got = false;
        try {
          final stats = await track.getReceiverStats();
          got = ((stats?.packetsReceived ?? 0) > 0) || ((stats?.bytesReceived ?? 0) > 0);
        } catch (_) {
          readable = false;
        }
        if (_closing || !identical(_flowPolls[identity], timer)) return;
        // Không đọc được thống kê (thiết bị / bản thư viện không hỗ trợ) hoặc đã đo quá lâu: coi như đã nhận (như trước khi đo).
        if (got || !readable || tries > 200) {
          timer.cancel();
          _flowPolls.remove(identity);
          if (_audioFlowing.add(identity)) _handlers.onChange();
        }
      } finally {
        busy = false;
      }
    });
  }

  void _stopAudioFlow(String identity) {
    _flowPolls.remove(identity)?.cancel();
    _audioFlowing.remove(identity);
  }

  @override
  Future<void> setMic(bool on) async {
    if (on && !(_local?.isMicrophoneEnabled() ?? false)) _handlers.onMicOpening?.call();
    await _local?.setMicrophoneEnabled(on);
    _handlers.onChange();
  }

  @override
  Future<void> setCamera(bool on, {bool frontCamera = true}) async {
    await _local?.setCameraEnabled(
      on,
      cameraCaptureOptions: on
          ? CameraCaptureOptions(
              cameraPosition: frontCamera ? CameraPosition.front : CameraPosition.back,
              params: VideoParametersPresets.h540_169,
            )
          : null,
    );
    _handlers.onChange();
  }

  @override
  Future<void> switchCamera({required bool frontCamera}) async {
    final track = _local?.getTrackPublicationBySource(TrackSource.camera)?.track;
    if (track is LocalVideoTrack) {
      await track.setCameraPosition(frontCamera ? CameraPosition.front : CameraPosition.back);
    }
    _handlers.onChange();
  }

  @override
  Future<void> setSpeaker(bool on) {
    _lastSpeaker = on;
    return AudioManager.instance.setSpeakerOutputPreferred(on);
  }

  @override
  Future<void> routeAudio(CallAudioRoute route) async {
    _lastPick = route == CallAudioRoute.off ? _lastPick : route;
    final id = switch (route) {
      CallAudioRoute.speaker => 'speaker',
      CallAudioRoute.earpiece => 'earpiece',
      CallAudioRoute.wiredHeadset => 'wired-headset',
      CallAudioRoute.bluetooth => 'bluetooth',
      CallAudioRoute.off => null,
    };
    if (id == null) return;
    if (route == CallAudioRoute.speaker || route == CallAudioRoute.earpiece) {
      await AudioManager.instance.setSpeakerOutputPreferred(route == CallAudioRoute.speaker);
    }
    try {
      final outputs = await Hardware.instance.audioOutputs();
      final device = outputs.where((d) => d.deviceId == id).firstOrNull;
      if (device != null) await Hardware.instance.selectAudioOutput(device);
    } catch (e) {
      debugPrint('[Call] routeAudio($id): $e');
    }
  }

  @override
  Future<void> setOutputMuted(bool muted) async {
    _outputMuted = muted;
    for (final participant in _room.remoteParticipants.values) {
      for (final publication in participant.audioTrackPublications) {
        final track = publication.track;
        if (track == null) continue;
        try {
          if (muted) {
            await track.disable();
          } else {
            await track.enable();
          }
        } catch (e) {
          debugPrint('[Call] setOutputMuted: $e');
        }
      }
    }
  }

  @override
  Future<void> sendChat(CallChatMessage message) async {
    final local = _local;
    if (local == null) throw StateError('Phòng cuộc gọi chưa sẵn sàng.');
    await local.publishData(utf8.encode(jsonEncode(message.toWire())), reliable: true, topic: kCallChatTopic);
  }

  @override
  Future<void> sendFile({
    required String messageId,
    required String name,
    required String type,
    required Uint8List bytes,
    required void Function(double progress) onProgress,
  }) async {
    final local = _local;
    if (local == null) throw StateError('Phòng cuộc gọi chưa sẵn sàng.');
    // `streamBytes` (không phải `sendFile`) để gắn id tin vào thuộc tính stream như web.
    final writer = await local.streamBytes(StreamBytesOptions(
      topic: kCallFileTopic,
      name: sanitizeCallFileName(name),
      mimeType: type,
      totalSize: bytes.length,
      attributes: {kCallFileAttrId: messageId},
    ));
    try {
      var reported = 0.0;
      for (var offset = 0; offset < bytes.length; offset += _sendSliceBytes) {
        final end = offset + _sendSliceBytes > bytes.length ? bytes.length : offset + _sendSliceBytes;
        await writer.write(Uint8List.sublistView(bytes, offset, end));
        final progress = end / bytes.length;
        if (progress - reported >= _progressStep) {
          reported = progress;
          onProgress(progress);
        }
      }
      await writer.close();
      onProgress(1);
    } catch (error) {
      try {
        await writer.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// Nhận một tệp: kiểm người gửi và dung lượng TRƯỚC khi đọc, đếm byte khi đọc, không bao giờ tự mở.
  Future<void> _receiveFile(ByteStreamReader reader, String identity) async {
    final info = reader.info;
    final size = info?.size ?? 0;
    if (info == null || !_room.remoteParticipants.containsKey(identity) || size <= 0 || size > kCallFileMaxBytes) {
      await _discard(reader);
      return;
    }
    final rawId = info.attributes[kCallFileAttrId];
    final fallbackId = info.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final messageId = rawId != null && _safeMessageId.hasMatch(rawId)
        ? rawId
        : (fallbackId.isEmpty ? 'file' : (fallbackId.length > 64 ? fallbackId.substring(0, 64) : fallbackId));
    final name = sanitizeCallFileName(info.name);
    final type = callFileTypeOf(name, info.mimeType);
    final id = '$identity:$messageId';
    if (!_handlers.onFileStart(CallIncomingFile(id: id, from: identity, name: name, size: size, type: type))) {
      await _discard(reader);
      return;
    }
    final builder = BytesBuilder(copy: false);
    var reported = 0.0;
    final done = Completer<void>();
    StreamSubscription<dynamic>? sub;
    void fail() {
      if (!done.isCompleted) done.completeError(StateError('Tệp nhận lỗi.'));
    }

    sub = reader.listen(
      (chunk) {
        builder.add(chunk.content);
        if (builder.length > size || builder.length > kCallFileMaxBytes) {
          unawaited(sub?.cancel());
          fail();
          return;
        }
        final progress = builder.length / size;
        if (progress - reported >= _progressStep) {
          reported = progress;
          _handlers.onFileProgress(id, progress > 1 ? 1 : progress);
        }
      },
      onError: (Object _) => fail(),
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    try {
      await done.future;
      if (builder.length != size) throw StateError('Tệp nhận không đủ.');
      _handlers.onFileDone(id, builder.takeBytes());
    } catch (_) {
      _handlers.onFileFailed(id);
    }
  }

  Future<void> _discard(ByteStreamReader reader) async {
    // Nghe rồi huỷ ngay: không giữ dữ liệu của stream bị từ chối.
    try {
      final sub = reader.listen((_) {}, onError: (Object _) {}, cancelOnError: true);
      await sub.cancel();
    } catch (_) {}
  }

  @override
  List<CallParticipantView> participants() {
    final local = _local;
    final speaking = _speakers.toSet();
    return [
      if (local != null) _viewOf(local, speaking),
      ..._room.remoteParticipants.values.map((p) => _viewOf(p, speaking)),
    ];
  }

  CallParticipantView _viewOf(Participant participant, Set<String> speaking) {
    final camera = participant.getTrackPublicationBySource(TrackSource.camera);
    final screen = participant.getTrackPublicationBySource(TrackSource.screenShareVideo);
    final cameraTrack = camera != null && !camera.muted ? camera.track : null;
    final screenTrack = screen != null && !screen.muted ? screen.track : null;
    final isLocal = participant is LocalParticipant;
    final audio = participant.audioTrackPublications;
    return CallParticipantView(
      identity: participant.identity,
      name: participant.name.isNotEmpty ? participant.name : participant.identity,
      isLocal: isLocal,
      speaking: speaking.contains(participant.identity) || participant.isSpeaking,
      micOn: participant.isMicrophoneEnabled(),
      // Người khác: đã nhận track tiếng của họ (đăng ký xong) — tiếng thật đã về tới máy này.
      audioReceiving: !isLocal && audio.any((publication) => publication.track != null),
      audioFlowing: isLocal ? null : (audio.any((publication) => publication.track != null) && _audioFlowing.contains(participant.identity)),
      micPublished: audio.isNotEmpty,
      mediaConnected: isLocal ? _room.connectionState == ConnectionState.connected : participant.state == ParticipantState.active,
      cameraOn: cameraTrack is VideoTrack,
      screenOn: screenTrack is VideoTrack,
      cameraTrack: cameraTrack is VideoTrack ? cameraTrack : null,
      screenTrack: screenTrack is VideoTrack ? screenTrack : null,
      quality: switch (participant.connectionQuality) {
        ConnectionQuality.excellent => CallNetworkQuality.excellent,
        ConnectionQuality.good => CallNetworkQuality.good,
        ConnectionQuality.poor => CallNetworkQuality.poor,
        ConnectionQuality.lost => CallNetworkQuality.lost,
        ConnectionQuality.unknown => CallNetworkQuality.unknown,
      },
    );
  }

  @override
  List<String> activeSpeakers() => List.of(_speakers);

  @override
  bool get micEnabled => _local?.isMicrophoneEnabled() ?? false;

  @override
  bool get cameraEnabled => _local?.isCameraEnabled() ?? false;
}

/// Lý do rời phòng của LiveKit → của bộ điều khiển. Tài khoản vừa vào phòng ở thiết bị khác (`duplicateIdentity`) KHÔNG được coi là
/// mất mạng: vào lại sẽ đẩy thiết bị kia ra, rồi nó lại đẩy máy này ra (đẩy qua đẩy lại).
CallRoomExit callRoomExitOf(DisconnectReason? reason) {
  switch (reason) {
    case DisconnectReason.participantRemoved:
    case DisconnectReason.roomDeleted:
      return CallRoomExit.removed;
    case DisconnectReason.duplicateIdentity:
      return CallRoomExit.replaced;
    case DisconnectReason.clientInitiated:
      return CallRoomExit.closed;
    default:
      return CallRoomExit.lost;
  }
}

/// Phân loại lỗi nối phòng của LiveKit (xem [CallRoomConnectException]).
String callConnectErrorKind(Object error) {
  if (error is ConnectException) {
    if (error.statusCode == 401 || error.statusCode == 403 || error.reason == ConnectionErrorReason.NotAllowed) {
      return CallRoomConnectException.unauthorized;
    }
    if (error.message.toLowerCase().contains('no internet')) return CallRoomConnectException.offline;
    if (error.reason == ConnectionErrorReason.Timeout) return CallRoomConnectException.timeout;
    return CallRoomConnectException.failed;
  }
  if (error is MediaConnectException || error is dart_async.TimeoutException || error is TimeoutException) {
    return CallRoomConnectException.timeout;
  }
  return CallRoomConnectException.failed;
}
