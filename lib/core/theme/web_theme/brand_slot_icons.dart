import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/auth/presentation/providers/auth_provider.dart';
import '../../network/api_client_helper.dart';

/// Icon thương hiệu theo "Vị trí sử dụng icon" của web (Super admin → Thư viện icon / Vị trí sử dụng icon).
///
/// Web đặt icon nào cho vị trí nào (vd. `module.hrm`, `sidebar.hrm.leave`) thì mobile vẽ đúng icon đó, lấy từ cùng API web dùng
/// (`GET /api/platform/v1/brand/slots/manifest`, có ETag). Vị trí chưa gán icon thì vẽ ảnh/icon sẵn có trong app.
class BrandSlotService extends ChangeNotifier {
  BrandSlotService._();

  static final BrandSlotService instance = BrandSlotService._();

  @visibleForTesting
  BrandSlotService.forTest();

  static const String _cacheKey = 'brand_slots.manifest.v1';
  static const Duration _staleAfter = Duration(minutes: 5);

  /// Thay lời gọi máy chủ trong test: nhận ETag đang có, trả (mã HTTP, thân, ETag mới).
  @visibleForTesting
  Future<(int, Object?, String?)> Function(String? etag)? fetcher;

  Map<String, String> _svg = const {};
  Map<String, String> _byAssetName = const {};
  String? _etag;
  String? _hash;
  DateTime? _fetchedAt;
  Future<void>? _loading;
  Dio? _dio;

  /// SVG của vị trí [slot] (null: web chưa gán icon cho vị trí đó).
  String? svgFor(String slot) => _svg[slot];

  /// Vị trí ứng với ảnh đóng gói `assets/images/icons/<tên>.png` (tên = mã vị trí, `.`/`-` thành `_`).
  String? slotForAsset(String assetPath) {
    final name = assetPath.split('/').last.split('.').first;
    return _byAssetName[name];
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final cached = jsonDecode(raw);
      if (cached is Map) _use(cached['manifest'], cached['etag'] as String?, notify: false);
    } catch (_) {}
  }

  Future<void> refresh({bool force = false}) {
    final at = _fetchedAt;
    if (!force && at != null && DateTime.now().difference(at) < _staleAfter) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    if (AuthProvider.instance?.isCustomerSession == true) return;
    final (status, body, etag) = await (fetcher ?? _fetch)(_etag);
    _fetchedAt = DateTime.now();
    if (status != 200 || body is! Map) return; // 304: giữ nguyên
    _use(body, etag, notify: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode({'manifest': body, 'etag': etag}));
    } catch (_) {}
  }

  Future<(int, Object?, String?)> _fetch(String? etag) async {
    try {
      final dio = _dio ??= () {
        final d = Dio(BaseOptions(
          baseUrl: AuthProvider.authBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
        ));
        ApiClientHelper.configureDio(d);
        return d;
      }();
      final res = await dio.get<Object?>(
        '/api/platform/v1/brand/slots/manifest',
        options: Options(
          headers: {'If-None-Match': ?etag},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      return (res.statusCode ?? 0, res.data, res.headers.value('etag'));
    } catch (_) {
      return (0, null, null);
    }
  }

  void _use(Object? manifest, String? etag, {required bool notify}) {
    if (manifest is! Map) return;
    final hash = manifest['hash']?.toString();
    final slots = manifest['slots'];
    if (slots is! Map) return;
    if (hash != null && hash == _hash) {
      _etag = etag ?? _etag;
      return;
    }
    final svg = <String, String>{};
    final byAsset = <String, String>{};
    slots.forEach((key, value) {
      if (key is! String || value is! Map) return;
      final rendered = brandSvgFromModel(value['model']);
      if (rendered == null) return;
      svg[key] = rendered;
      byAsset[key.replaceAll(RegExp(r'[.\-]'), '_')] = key;
    });
    _svg = svg;
    _byAssetName = byAsset;
    _hash = hash;
    _etag = etag;
    if (notify) notifyListeners();
  }
}

/// Dựng chuỗi SVG từ `IconSvgModel` của web (`viewBox`, `rootAttrs`, `defs`, `children`), như `AppIcon` của web.
/// Thẻ gốc không khai báo `stroke` thì không có nét (web ép `stroke: none` để CSS ngoài không chảy vào).
String? brandSvgFromModel(Object? model) {
  if (model is! Map) return null;
  final viewBox = model['viewBox'];
  if (viewBox is! String || viewBox.isEmpty) return null;
  final root = <String, String>{};
  final rawRoot = model['rootAttrs'];
  if (rawRoot is Map) {
    rawRoot.forEach((k, v) {
      if (k is String && v != null && _safeAttr.hasMatch(k)) root[k] = '$v';
    });
  }
  root.putIfAbsent('stroke', () => 'none');
  root.remove('style');
  final b = StringBuffer('<svg xmlns="http://www.w3.org/2000/svg" viewBox="${_esc(viewBox)}"');
  root.forEach((k, v) => b.write(' $k="${_esc(v)}"'));
  b.write('>');
  final defs = model['defs'];
  if (defs is List && defs.isNotEmpty) {
    b.write('<defs>');
    for (final node in defs) {
      _node(b, node);
    }
    b.write('</defs>');
  }
  final children = model['children'];
  if (children is List) {
    for (final node in children) {
      _node(b, node);
    }
  }
  b.write('</svg>');
  return b.toString();
}

const Set<String> _tags = {
  'path', 'rect', 'ellipse', 'circle', 'g', 'symbol', 'defs', 'linearGradient', 'radialGradient', 'stop', 'mask',
};
final RegExp _safeAttr = RegExp(r'^[a-zA-Z][a-zA-Z0-9:_-]*$');

void _node(StringBuffer b, Object? node) {
  if (node is! Map) return;
  final tag = node['tag'];
  if (tag is! String || !_tags.contains(tag)) return;
  b.write('<$tag');
  final attrs = node['attrs'];
  if (attrs is Map) {
    attrs.forEach((k, v) {
      if (k is String && k != 'style' && v != null && _safeAttr.hasMatch(k)) b.write(' $k="${_esc('$v')}"');
    });
  }
  final children = node['children'];
  if (children is List && children.isNotEmpty) {
    b.write('>');
    for (final child in children) {
      _node(b, child);
    }
    b.write('</$tag>');
  } else {
    b.write('/>');
  }
}

String _esc(String v) =>
    v.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Icon của vị trí [slot]. Web chưa gán icon thì vẽ [fallback].
/// Icon chế độ `mono` của web dùng `currentColor`: lấy [color] hoặc màu icon của theme.
class BrandSlotIcon extends StatelessWidget {
  const BrandSlotIcon({super.key, required this.slot, this.size = 24, this.color, this.fallback});

  final String slot;
  final double size;
  final Color? color;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BrandSlotService.instance,
      builder: (context, _) {
        final svg = BrandSlotService.instance.svgFor(slot);
        if (svg == null) return fallback ?? SizedBox(width: size, height: size);
        return SvgPicture.string(
          svg,
          width: size,
          height: size,
          theme: SvgTheme(currentColor: color ?? IconTheme.of(context).color ?? const Color(0xFF334155)),
        );
      },
    );
  }
}

/// Ảnh ô chức năng đóng gói sẵn (`assets/images/icons/<vị trí>.png`, ô trắng bo góc có icon). Web gán icon cho vị trí đó thì
/// vẽ icon web trong ô trắng cùng kiểu; không thì vẽ ảnh cũ; ảnh lỗi thì [fallback].
class BrandAssetTile extends StatelessWidget {
  const BrandAssetTile({super.key, required this.asset, required this.size, required this.fallback});

  final String asset;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BrandSlotService.instance,
      builder: (context, _) {
        final service = BrandSlotService.instance;
        final slot = service.slotForAsset(asset);
        final svg = slot == null ? null : service.svgFor(slot);
        if (svg == null) {
          return Image.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
        }
        return SizedBox(
          width: size,
          height: size,
          child: Center(
            child: SvgPicture.string(
              svg,
              width: size * 0.56,
              height: size * 0.56,
              theme: SvgTheme(currentColor: IconTheme.of(context).color ?? const Color(0xFF2563EB)),
            ),
          ),
        );
      },
    );
  }
}
