// API phiên âm thanh cho CallKit của livekit_client (externalCallSystem, setEngineAvailability) còn gắn nhãn thử nghiệm;
// phiên bản được ghim cứng 2.13.2 trong pubspec nên không đổi ngầm.
// ignore_for_file: experimental_member_use
import 'dart:async';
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
        _handlers.onChange();
      })
      ..on<TrackUnsubscribedEvent>(change)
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
      ..on<RoomReconnectingEvent>((_) => _handlers.onConnection(CallConnection.reconnecting))
      ..on<RoomReconnectedEvent>((_) {
        _handlers.onConnection(CallConnection.connected);
        _handlers.onChange();
      })
      ..on<RoomDisconnectedEvent>((event) {
        if (_closing) return;
        final reason = event.reason;
        final removed = reason == DisconnectReason.participantRemoved || reason == DisconnectReason.roomDeleted;
        final closed = reason == DisconnectReason.clientInitiated;
        _handlers.onDisconnected(removed ? CallRoomExit.removed : closed ? CallRoomExit.closed : CallRoomExit.lost);
      });
    _room.registerByteStreamHandler(kCallFileTopic, (reader, identity) => unawaited(_receiveFile(reader, identity)));
  }

  final CallRoomHandlers _handlers;
  final Room _room;
  late final EventsListener<RoomEvent> _listener;
  List<String> _speakers = const [];
  bool _closing = false;
  bool _outputMuted = false;
  bool _callKit = false;

  /// Lần thiết lập phiên âm thanh gần nhất (phòng mới khi vào lại): phòng cũ dọn muộn không được trả phiên đè lên phòng mới.
  static int _audioEpoch = 0;
  int _epoch = 0;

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
  Future<void> connect(String url, String token, CallJoinMedia media) async {
    _callKit = media.callKit;
    _epoch = ++_audioEpoch;
    await _prepareAudioSession(callKit: media.callKit);
    // Loa đặt TRƯỚC khi nối: gọi thoại không bị "phụt" ra loa ngoài một nhịp rồi mới về loa trong.
    await setSpeaker(media.speakerOn).catchError((Object _) {});
    // Android: chế độ gọi (MODE_IN_COMMUNICATION + audio focus) phải có TRƯỚC khi micro mở để khử vọng phần cứng ăn đúng — như
    // khi bật micro sau khi nối (LiveKit gọi lại hàm này trong `connect`, không có tác dụng phụ).
    if (media.micOn && !kIsWeb && Platform.isAndroid) {
      try {
        // ignore: invalid_use_of_internal_member
        await AudioManager.instance.applyOptionsForConnect();
      } catch (e) {
        debugPrint('[Call] apply audio session before mic failed: $e');
      }
    }
    // Mở micro SONG SONG với bắt tay/ICE (thay vì đợi nối xong mới mở): người gọi nghe tiếng mình sớm hơn.
    final Future<LocalAudioTrack?> micTrack = media.micOn
        ? LocalAudioTrack.create(kCallAudioCapture).then<LocalAudioTrack?>((t) => t, onError: (Object error) {
            _handlers.onDeviceError(error, 'mic');
            return null;
          })
        : Future<LocalAudioTrack?>.value(null);
    try {
      await _room.connect(url, token, connectOptions: const ConnectOptions(autoSubscribe: true));
    } catch (_) {
      final track = await micTrack;
      if (track != null) unawaited(track.stop().then((_) {}, onError: (Object _) {}));
      rethrow;
    }
    final pick = media.audioPick;
    if (pick != null) await routeAudio(pick).catchError((Object _) {});
    if (media.outputMuted) await setOutputMuted(true).catchError((Object _) {});
    // Mic/camera có thể thất bại (bị từ chối quyền, thiết bị bận): vẫn vào phòng được, giao diện báo lý do.
    final track = await micTrack;
    if (track != null) {
      try {
        await _local?.publishAudioTrack(track, publishOptions: kCallAudioPublish);
      } catch (_) {
        unawaited(track.stop().then((_) {}, onError: (Object _) {}));
        // Đăng sẵn thất bại: thử đường thường một lần (tự tạo lại track).
        await setMic(true).catchError((Object error) => _handlers.onDeviceError(error, 'mic'));
      }
    }
    if (media.cameraOn) {
      await setCamera(true, frontCamera: media.frontCamera).catchError((Object error) => _handlers.onDeviceError(error, 'camera'));
    }
    _handlers.onChange();
  }

  @override
  void disconnect() {
    _closing = true;
    unawaited(() async {
      try {
        _room.unregisterByteStreamHandler(kCallFileTopic);
        await _room.disconnect();
      } catch (e) {
        debugPrint('[Call] disconnect: $e');
      }
      await _listener.dispose();
      await _room.dispose();
      if (_callKit && _epoch == _audioEpoch) await _releaseCallKitAudio();
    }());
  }

  @override
  Future<void> setMic(bool on) async {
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
  Future<void> setSpeaker(bool on) => AudioManager.instance.setSpeakerOutputPreferred(on);

  @override
  Future<void> routeAudio(CallAudioRoute route) async {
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
    return CallParticipantView(
      identity: participant.identity,
      name: participant.name.isNotEmpty ? participant.name : participant.identity,
      isLocal: participant is LocalParticipant,
      speaking: speaking.contains(participant.identity) || participant.isSpeaking,
      micOn: participant.isMicrophoneEnabled(),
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
