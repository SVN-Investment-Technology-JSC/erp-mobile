import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../domain/mail_frame.dart';
import 'mail_html_view.dart';

/// Nội dung thư HTML: hiển thị đúng định dạng gốc như trên web (màu, bảng, nút bấm, ảnh khi cho phép, đoạn ẩn vẫn ẩn).
/// Máy không có WebView (môi trường test) thì dựng đơn giản bằng widget gốc.
class MailBodyView extends StatelessWidget {
  final String html;
  final bool allowRemoteImages;
  final void Function(String url) onLink;

  const MailBodyView({super.key, required this.html, required this.allowRemoteImages, required this.onLink});

  @override
  Widget build(BuildContext context) {
    if (WebViewPlatform.instance == null) return MailHtmlView(html: html, onLink: onLink);
    return MailWebView(key: ValueKey('${allowRemoteImages ? 1 : 0}:${html.hashCode}'), html: html, allowRemoteImages: allowRemoteImages, onLink: onLink);
  }
}

/// Khung WebView cho thư: script của thư không chạy (máy chủ đã bỏ, CSP chặn thêm), chỉ tải ảnh ngoài khi cho phép,
/// chạm liên kết mở ngoài app. Cao đúng bằng nội dung để cuộn chung với tiêu đề thư; thư rộng thì thu nhỏ cho vừa màn hình.
class MailWebView extends StatefulWidget {
  final String html;
  final bool allowRemoteImages;
  final void Function(String url) onLink;

  const MailWebView({super.key, required this.html, required this.allowRemoteImages, required this.onLink});

  @override
  State<MailWebView> createState() => _MailWebViewState();
}

class _MailWebViewState extends State<MailWebView> {
  WebViewController? _controller;
  double? _height;
  bool _fallback = false;
  Timer? _guard;

  bool get _android => WebViewPlatform.instance is AndroidWebViewPlatform;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final percent = (MediaQuery.textScalerOf(context).scale(100)).round();
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel('EpMail', onMessageReceived: _onHeight)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (mailFrameStaysInside(request.url)) return NavigationDecision.navigate;
            if (request.isMainFrame) widget.onLink(request.url);
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) => _fit(),
        ),
      );
    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setTextZoom(percent.clamp(50, 300)));
    }
    controller.loadHtmlString(mailFrameDocument(widget.html, allowRemoteImages: widget.allowRemoteImages, textSizePercent: _android ? 100 : percent));
    _controller = controller;
  }

  void _onHeight(JavaScriptMessage message) {
    final h = double.tryParse(message.message);
    if (h == null || !mounted) return;
    _guard?.cancel();
    setState(() {
      _height = h.clamp(24, 200000).toDouble();
      _fallback = false;
    });
  }

  Future<void> _fit() async {
    _guard?.cancel();
    // Không đo được (WebView cũ chặn script của app) thì cho khung cố định, cuộn bên trong.
    _guard = Timer(const Duration(seconds: 3), () {
      if (mounted && _height == null) setState(() => _fallback = true);
    });
    try {
      await _controller?.runJavaScript(mailFrameFitScript);
    } catch (_) {
      if (mounted && _height == null) setState(() => _fallback = true);
    }
  }

  @override
  void dispose() {
    _guard?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final screen = MediaQuery.sizeOf(context).height;
    final height = _fallback ? screen * 0.7 : (_height ?? 120);
    final params = _android
        // Hybrid composition: thư dài (cao hơn giới hạn texture của GPU) vẫn hiển thị đủ.
        ? AndroidWebViewWidgetCreationParams(controller: controller.platform, displayWithHybridComposition: true, gestureRecognizers: _gestures)
        : PlatformWebViewWidgetCreationParams(controller: controller.platform, gestureRecognizers: _gestures);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          WebViewWidget.fromPlatformCreationParams(params: params),
          if (_height == null && !_fallback) const Positioned(top: 24, left: 0, right: 0, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))),
        ],
      ),
    );
  }

  /// Bình thường cuộn thuộc về trang (khung cao bằng nội dung); chỉ khi khung cố định mới cho WebView cuộn dọc bên trong.
  Set<Factory<OneSequenceGestureRecognizer>> get _gestures => _fallback ? {Factory<VerticalDragGestureRecognizer>(VerticalDragGestureRecognizer.new)} : const <Factory<OneSequenceGestureRecognizer>>{};
}
