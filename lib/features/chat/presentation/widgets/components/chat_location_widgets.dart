import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/location/location_provider.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/realtime/realtime_service.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../data/models/chat_location.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import '../../../data/services/live_location_service.dart';
import '../../../../../core/lifecycle/polling_controller.dart';
import '../../../domain/chat_location_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../thread/chat_mine_colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Tiêu đề trình duyệt gửi kèm khi tải ô bản đồ (chính sách dùng OpenStreetMap cần nhận diện ứng dụng).
const Map<String, String> kTileHeaders = {'User-Agent': 'SVN-ERP-Mobile/1.0 (chat location)'};

/// Bản đồ tĩnh của thẻ vị trí. Máy chủ có cấu hình Google (`provider = google`) thì dùng ảnh kiểu Google Maps lấy qua máy chủ ERP ([googlePath], kèm cookie
/// phiên; khoá Google không nằm trong app); không thì (hoặc ảnh lỗi) tự dựng từ ô OpenStreetMap: ghim ở [marker], đường [track] (hành trình) nếu có.
class LocationMapView extends StatefulWidget {
  const LocationMapView({
    super.key,
    required this.marker,
    this.track = const [],
    required this.width,
    required this.height,
    this.zoom,
    this.tileBuilder,
    this.googlePath,
  });

  final LatLng marker;
  final List<LatLng> track;
  final double width;
  final double height;

  /// Cố định mức phóng (vắng thì tự vừa các điểm).
  final int? zoom;

  /// Thay cách vẽ ô (thử nghiệm không tải mạng).
  final Widget Function(PlacedTile tile)? tileBuilder;

  /// Đường ảnh bản đồ Google qua máy chủ (xem [messageMapPath] / [pointMapPath]); vắng thì luôn dùng OpenStreetMap.
  final String? googlePath;

  /// Nguồn nhà cung cấp bản đồ và cookie phiên (thay được khi thử nghiệm).
  static Future<String> Function() providerLoader = () => ChatService().getMapProvider();
  static Future<Map<String, String>> Function() headersLoader = () async {
    final cookies = await AuthProvider.getStoredCookies();
    return {if (cookies != null && cookies.isNotEmpty) 'Cookie': cookies};
  };

  @override
  State<LocationMapView> createState() => _LocationMapViewState();
}

class _LocationMapViewState extends State<LocationMapView> {
  String? _provider;
  Map<String, String> _headers = const {};
  bool _googleFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.googlePath != null) unawaited(_load());
  }

  Future<void> _load() async {
    final provider = await LocationMapView.providerLoader();
    final headers = provider == 'google' ? await LocationMapView.headersLoader() : const <String, String>{};
    if (!mounted) return;
    setState(() {
      _provider = provider;
      _headers = headers;
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = widget.height;
    final googlePath = widget.googlePath;
    if (googlePath != null && _provider == null) {
      // Chờ máy chủ cho biết dùng bản đồ nào (tránh nháy OpenStreetMap rồi đổi sang Google).
      return ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: width, height: height, child: ColoredBox(color: Colors.grey.shade300)));
    }
    if (googlePath != null && _provider == 'google' && !_googleFailed) {
      return Semantics(
        label: 'Bản đồ vị trí',
        image: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: width,
            height: height,
            child: Image.network(
              '${AuthProvider.authBaseUrl}${withMapScale(googlePath, MediaQuery.devicePixelRatioOf(context) > 1.5 ? 2 : 1)}',
              key: const Key('googleMap'),
              headers: _headers,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) {
                // Hết hạn mức / khoá sai / mất mạng: chuyển sang OpenStreetMap.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_googleFailed) setState(() => _googleFailed = true);
                });
                return ColoredBox(color: Colors.grey.shade300);
              },
            ),
          ),
        ),
      );
    }
    return _buildOsm();
  }

  Widget _buildOsm() {
    final width = widget.width;
    final height = widget.height;
    final fitted = fitMapView([widget.marker, ...widget.track], width, height, single: widget.zoom ?? 16);
    final view = (widget.zoom != null && widget.track.isEmpty) ? MapView(center: fitted.center, zoom: widget.zoom!, width: width, height: height) : fitted;
    final tiles = tilesForView(view);
    final pin = pixelFor(widget.marker, view);
    final path = [for (final p in widget.track) pixelFor(p, view)];
    return Semantics(
      label: 'Bản đồ vị trí',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(child: ColoredBox(color: Colors.grey.shade300)),
              for (final tile in tiles)
                Positioned(
                  left: tile.left,
                  top: tile.top,
                  width: kTileSize,
                  height: kTileSize,
                  child: widget.tileBuilder != null
                      ? widget.tileBuilder!(tile)
                      : Image.network(tile.url, headers: kTileHeaders, width: kTileSize, height: kTileSize, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
              if (path.length > 1) Positioned.fill(child: CustomPaint(painter: _TrackPainter(path))),
              Positioned(
                left: pin.x - 16,
                top: pin.y - 32,
                child: const BrandSlotIcon(
                  slot: MobileIconSlots.chatLocationMarker,
                  size: 32,
                  color: WebPalette.danger500,
                  fallback: Icon(LucideIcons.mapPin, size: 32, color: WebPalette.danger500, shadows: [Shadow(blurRadius: 3, color: Colors.black38)]),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  color: Colors.white70,
                  child: const Text(kMapAttribution, style: TextStyle(fontSize: 10, color: WebPalette.neutral600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.points);

  final List<({double x, double y})> points;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(points.first.x, points.first.y);
    for (final p in points.skip(1)) {
      path.lineTo(p.x, p.y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = WebPalette.info500
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(points.first.x, points.first.y), 5, Paint()..color = WebPalette.success500);
  }

  @override
  bool shouldRepaint(covariant _TrackPainter oldDelegate) => oldDelegate.points.length != points.length || oldDelegate.points.lastOrNull != points.lastOrNull;
}

/// Đổi `scale` trong đường ảnh bản đồ: màn hình nét cao lấy ảnh gấp đôi cho sắc.
@visibleForTesting
String withMapScale(String path, int scale) {
  final uri = Uri.parse(path);
  return uri.replace(queryParameters: {...uri.queryParameters, 'scale': '$scale'}).toString();
}

Future<void> _open(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) AppToast.show(context, 'Không mở được ứng dụng bản đồ.', isError: true);
}

/// Thẻ vị trí trong bong bóng tin (như Zalo): bản đồ có ghim, mô tả, trạng thái và các nút Mở bản đồ / Chỉ đường / Hành trình / Dừng chia sẻ.
class ChatLocationCard extends StatefulWidget {
  const ChatLocationCard({super.key, required this.message, required this.isMe, this.width = 240, this.now, this.source});

  final ChatMessage message;
  final bool isMe;
  final double width;

  /// Nguồn riêng của khung chat (chat với khách: dừng / hành trình qua đường Connect, bản đồ OpenStreetMap); null là chat nội bộ.
  final ChatLocationSource? source;

  /// Đồng hồ (thử nghiệm).
  final DateTime Function()? now;

  @override
  State<ChatLocationCard> createState() => _ChatLocationCardState();
}

class _ChatLocationCardState extends State<ChatLocationCard> {
  PollingController? _tick;
  bool _stopping = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    // Dòng "còn N phút" chạy tiếp mà không cần tải lại tin.
    _tick = PollingController(
      name: 'chat_location_card_tick',
      interval: const Duration(seconds: 30),
      onTick: () {
        if (mounted && widget.message.location?.liveUntil != null) setState(() {});
      },
    )..start();
  }

  @override
  void dispose() {
    _tick?.dispose();
    super.dispose();
  }

  Future<void> _stop() async {
    final message = widget.message;
    setState(() => _stopping = true);
    try {
      if (LiveLocationService.instance.isSharing(message.id)) {
        await LiveLocationService.instance.stop(message.id);
      } else if (widget.source != null) {
        await widget.source!.api.stop(message.conversationId, message.id);
      } else {
        await ChatService().stopLiveLocation(message.conversationId, message.id);
      }
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.message.location!;
    final live = location.isLiveAt(_now);
    final text = widget.isMe ? ChatMine.fg(context) : WebPalette.neutral900;
    final muted = widget.isMe ? ChatMine.sub(context) : WebPalette.neutral500;
    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LocationMapView(
            marker: location.point,
            width: widget.width,
            height: 140,
            googlePath: widget.source != null ? null : messageMapPath(widget.message.conversationId, widget.message.id, widget.width, 140, location.updatedAt.toUtc().toIso8601String()),
          ),
          const SizedBox(height: 6),
          Text(
            location.label ?? (location.isLiveShare ? 'Vị trí trực tiếp' : 'Vị trí đã chia sẻ'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: text),
          ),
          Text(
            location.statusAt(_now),
            style: TextStyle(fontSize: 12.5, fontWeight: live ? FontWeight.w700 : FontWeight.w400, color: live ? (widget.isMe ? ChatMine.fg(context) : WebPalette.success600X15803d) : muted),
          ),
          Text(
            '${coordinatesText(location.point)}${location.accuracy != null ? ' · sai số ${location.accuracy!.round()} m' : ''}${location.isLiveShare && location.distanceMeters > 0 ? ' · đã đi ${formatDistance(location.distanceMeters)}' : ''}',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              _CardAction(
                key: Key('locOpen-${widget.message.id}'),
                slot: MobileIconSlots.chatLocationOpenMap,
                icon: LucideIcons.externalLink,
                label: 'Mở bản đồ',
                isMe: widget.isMe,
                onTap: () => _open(context, googleMapsLink(location.point)),
              ),
              if (!widget.isMe)
                _CardAction(
                  key: Key('locDirections-${widget.message.id}'),
                  slot: MobileIconSlots.chatLocationDirections,
                  icon: LucideIcons.navigation,
                  label: 'Chỉ đường',
                  isMe: widget.isMe,
                  onTap: () => _open(context, directionsLink(location.point)),
                ),
              if (location.isLiveShare)
                _CardAction(
                  key: Key('locTrail-${widget.message.id}'),
                  slot: MobileIconSlots.chatLocationTrail,
                  icon: LucideIcons.route,
                  label: 'Hành trình',
                  isMe: widget.isMe,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LocationTrailScreen(
                        conversationId: widget.message.conversationId,
                        messageId: widget.message.id,
                        initial: location,
                        loader: widget.source?.trail,
                        realtime: widget.source == null,
                        changes: widget.source?.changes?.call(widget.message.conversationId),
                        googleMaps: widget.source == null,
                      ),
                    ),
                  ),
                ),
              if (widget.isMe && live)
                _CardAction(key: Key('locStop-${widget.message.id}'), slot: MobileIconSlots.chatLocationStop, icon: LucideIcons.circleStop, label: 'Dừng chia sẻ', isMe: widget.isMe, onTap: _stopping ? null : _stop),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({super.key, required this.icon, required this.label, required this.isMe, required this.onTap, this.slot});

  final IconData icon;
  final String? slot;
  final String label;
  final bool isMe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = isMe ? ChatMine.fg(context) : WebPalette.info600X1d4ed8;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandSlotIcon.lucide(slot, icon, size: 15, color: onTap == null ? color.withValues(alpha: 0.5) : color),
            const SizedBox(width: 3),
            // Chữ to / thẻ hẹp: nhãn co lại (cắt "…") thay vì tràn khỏi thẻ.
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onTap == null ? color.withValues(alpha: 0.5) : color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Màn xem HÀNH TRÌNH của một lần chia sẻ vị trí trực tiếp: bản đồ lớn với đường đã đi, quãng đường, thời gian; tự cập nhật khi có điểm mới.
class LocationTrailScreen extends StatefulWidget {
  const LocationTrailScreen({
    super.key,
    required this.conversationId,
    required this.messageId,
    required this.initial,
    this.loader,
    this.realtime = true,
    this.changes,
    this.googleMaps = true,
  });

  /// Tín hiệu "hội thoại vừa đổi" của nguồn riêng (chat với khách): tải lại hành trình.
  final Stream<void>? changes;

  /// Dùng ảnh bản đồ Google qua máy chủ chat nội bộ (chat với khách: chỉ OpenStreetMap).
  final bool googleMaps;

  final String conversationId;
  final String messageId;
  final ChatLocation initial;

  /// Thay cách tải hành trình (thử nghiệm).
  final Future<ChatLocationTrail?> Function(String conversationId, String messageId)? loader;

  /// Nghe tín hiệu realtime để tải lại khi có điểm mới (tắt khi thử nghiệm).
  final bool realtime;

  @override
  State<LocationTrailScreen> createState() => _LocationTrailScreenState();
}

class _LocationTrailScreenState extends State<LocationTrailScreen> {
  late ChatLocation _location = widget.initial;
  List<ChatLocationPoint> _points = const [];
  bool _loading = true;
  String? _error;
  PollingController? _tick;
  VoidCallback? _offRealtime;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _changes = widget.changes?.listen((_) {
      if (mounted) unawaited(_load());
    });
    _tick = PollingController(
      name: 'chat_location_trail_tick',
      interval: const Duration(seconds: 30),
      onTick: () {
        if (mounted) setState(() {});
      },
    )..start();
    // Có điểm mới (người gửi đang chia sẻ): tải lại hành trình.
    if (widget.realtime) {
      _offRealtime = RealtimeService.instance.listen('core.chat.changed', (data) {
        if (data['conversationId']?.toString() == widget.conversationId && data['messageId']?.toString() == widget.messageId && data['change']?.toString() == 'location.updated') {
          unawaited(_load());
        }
      });
    }
  }

  @override
  void dispose() {
    _tick?.dispose();
    _offRealtime?.call();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final loader = widget.loader ?? ((c, m) => ChatService().getLocationTrail(c, m));
    final trail = await loader(widget.conversationId, widget.messageId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (trail == null) {
        _error = 'Không tải được hành trình.';
      } else {
        _error = null;
        _points = trail.points;
        _location = trail.location;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final live = _location.isLiveAt(now);
    final start = _points.isNotEmpty ? _points.first.at : _location.startedAt;
    final end = live ? now : (_location.endedAt ?? _location.updatedAt);
    final seconds = end.difference(start).inSeconds.clamp(0, 1 << 30).toDouble();
    final track = [for (final p in simplifyPoints(_points)) p.point];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_location.label == null ? 'Hành trình' : 'Hành trình: ${_location.label}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth - 24;
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                LocationMapView(
                  marker: _location.point,
                  track: track,
                  width: width,
                  height: (width * 0.9).clamp(240, 460).toDouble(),
                  googlePath: !widget.googleMaps
                      ? null
                      : messageMapPath(widget.conversationId, widget.messageId, width, (width * 0.9).clamp(240, 460).toDouble(), '${_location.updatedAt.toUtc().toIso8601String()}.${_points.length}'),
                ),
                const SizedBox(height: 12),
                if (_loading) const LinearProgressIndicator(minHeight: 2),
                if (_error != null) Text(_error!, style: const TextStyle(color: WebPalette.danger500)),
                _Stat(label: 'Trạng thái', value: _location.statusAt(now)),
                _Stat(label: 'Quãng đường', value: formatDistance(_location.distanceMeters)),
                _Stat(label: 'Thời gian', value: formatDuration(seconds)),
                _Stat(label: 'Số điểm', value: '${_points.length}'),
                const SizedBox(height: 8),
                Text('Vị trí mới nhất: ${coordinatesText(_location.point)}', style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
                const SizedBox(height: 8),
                OutlinedButton.icon(onPressed: () => _open(context, googleMapsLink(_location.point)), icon: BrandSlotIcon.lucide(MobileIconSlots.chatLocationOpenMap, LucideIcons.externalLink, size: 18), label: const Text('Mở bản đồ')),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: WebPalette.neutral500, fontSize: 13)),
          ),
          const SizedBox(width: 8),
          // Trạng thái dài ("Đang chia sẻ trực tiếp, còn …") xuống dòng thay vì tràn ở màn hẹp / chữ to.
          Flexible(
            flex: 2,
            child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          ),
        ],
      ),
    );
  }
}

/// Lựa chọn của người dùng ở hộp chia sẻ vị trí.
class LocationShareChoice {
  const LocationShareChoice({required this.lat, required this.lng, this.accuracy, this.label, this.liveMinutes});

  final double lat;
  final double lng;
  final double? accuracy;
  final String? label;

  /// null = gửi vị trí tĩnh; có = chia sẻ trực tiếp chừng này phút.
  final int? liveMinutes;
}

/// Hộp "Chia sẻ vị trí" (như Zalo): lấy vị trí hiện tại, xem trên bản đồ, nhập mô tả rồi chọn gửi một lần hoặc chia sẻ trực tiếp 15 phút / 1 giờ / 8 giờ.
/// [allowLive] tắt ở cuộc chung toàn công ty. [locate] thay cách lấy vị trí (thử nghiệm). [googleMaps]: ảnh bản đồ Google qua máy chủ chat nội
/// bộ (chat với khách: chỉ OpenStreetMap, không gọi API ERP).
Future<LocationShareChoice?> showShareLocationSheet(
  BuildContext context, {
  required bool allowLive,
  Future<DeviceFixLike> Function()? locate,
  Widget Function(PlacedTile tile)? tileBuilder,
  bool googleMaps = true,
}) {
  return showModalBottomSheet<LocationShareChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => ShareLocationSheet(allowLive: allowLive, locate: locate ?? ShareLocationSheet.debugLocate, tileBuilder: tileBuilder, googleMaps: googleMaps),
  );
}

/// Vị trí lấy được (hoặc lý do không lấy được).
class DeviceFixLike {
  const DeviceFixLike.ok(this.lat, this.lng, this.accuracy) : failure = null;
  const DeviceFixLike.failed(this.failure) : lat = null, lng = null, accuracy = null;

  final double? lat;
  final double? lng;
  final double? accuracy;

  /// Mã lý do (xem [locationFailureText]); null = lấy được.
  final String? failure;

  bool get isOk => failure == null && lat != null && lng != null;
}

Future<DeviceFixLike> _realLocate() async {
  final fix = await const RealLocationProvider().getFix();
  if (fix.isOk) return DeviceFixLike.ok(fix.latitude!, fix.longitude!, fix.accuracy);
  return DeviceFixLike.failed(fix.status.name);
}

class ShareLocationSheet extends StatefulWidget {
  const ShareLocationSheet({super.key, required this.allowLive, this.locate, this.tileBuilder, this.googleMaps = true});

  /// Thay cách lấy vị trí cho mọi hộp mở từ khung chat (thử nghiệm); null là vị trí thật của máy.
  @visibleForTesting
  static Future<DeviceFixLike> Function()? debugLocate;

  final bool allowLive;
  final bool googleMaps;
  final Future<DeviceFixLike> Function()? locate;
  final Widget Function(PlacedTile tile)? tileBuilder;

  @override
  State<ShareLocationSheet> createState() => _ShareLocationSheetState();
}

class _ShareLocationSheetState extends State<ShareLocationSheet> {
  final _label = TextEditingController();
  DeviceFixLike? _fix;
  bool _locating = true;
  bool _live = false;
  int _minutes = kLiveLocationMinutes[1];

  static const _labels = {15: '15 phút', 60: '1 giờ', 480: '8 giờ'};

  @override
  void initState() {
    super.initState();
    unawaited(_locate());
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final fix = await (widget.locate ?? _realLocate)();
    if (!mounted) return;
    setState(() {
      _fix = fix;
      _locating = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Chia sẻ vị trí', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (_locating)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 10),
                    Flexible(child: Text('Đang xác định vị trí của bạn…')),
                  ],
                ),
              )
            else if (fix == null || !fix.isOk) ...[
              Text(
                locationFailureText(fix?.failure ?? 'failed'),
                key: const Key('locError'),
                style: const TextStyle(color: WebPalette.danger500),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(onPressed: _locate, child: const Text('Thử lại')),
              ),
            ] else ...[
              LayoutBuilder(
                builder: (context, constraints) => LocationMapView(
                  marker: LatLng(fix.lat!, fix.lng!),
                  width: constraints.maxWidth,
                  height: 200,
                  zoom: 17,
                  tileBuilder: widget.tileBuilder,
                  googlePath: widget.googleMaps ? pointMapPath(LatLng(fix.lat!, fix.lng!), 17, constraints.maxWidth, 200) : null,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${coordinatesText(LatLng(fix.lat!, fix.lng!))}${fix.accuracy != null ? ' · sai số khoảng ${fix.accuracy!.round()} m' : ''}',
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('locLabel'),
                controller: _label,
                maxLength: kLocationLabelMax,
                decoration: const InputDecoration(labelText: 'Mô tả vị trí (không bắt buộc)', hintText: 'Ví dụ: Cổng chính nhà máy', border: OutlineInputBorder(), isDense: true),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ModeTile(key: const Key('locModeOnce'), title: 'Gửi vị trí hiện tại', subtitle: 'Gửi một lần', selected: !_live, onTap: () => setState(() => _live = false)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ModeTile(
                      key: const Key('locModeLive'),
                      title: 'Chia sẻ trực tiếp',
                      subtitle: 'Kèm hành trình',
                      selected: _live,
                      enabled: widget.allowLive,
                      onTap: () => setState(() => _live = true),
                    ),
                  ),
                ],
              ),
              if (_live) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in kLiveLocationMinutes)
                      ChoiceChip(key: Key('locMin-$m'), label: Text(_labels[m] ?? '$m phút'), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('Giữ ứng dụng mở để vị trí cập nhật theo bạn.', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
              ],
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('locSend'),
              onPressed: (fix != null && fix.isOk)
                  ? () => Navigator.of(context).pop(
                      LocationShareChoice(lat: fix.lat!, lng: fix.lng!, accuracy: fix.accuracy, label: _label.text.trim().isEmpty ? null : _label.text.trim(), liveMinutes: _live ? _minutes : null),
                    )
                  : null,
              child: Text(_live ? 'Bắt đầu chia sẻ' : 'Gửi vị trí'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({super.key, required this.title, required this.subtitle, required this.selected, required this.onTap, this.enabled = true});

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? WebPalette.info500 : WebPalette.neutral300),
            color: selected ? WebPalette.neutral100Xeff6ff : Colors.white,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Text(subtitle, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
            ],
          ),
        ),
      ),
    );
  }
}
