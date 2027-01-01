import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Bản dựng đơn giản bằng widget gốc (khi máy không có WebView, xem [MailBodyView]) cho HTML thư ĐÃ LÀM SẠCH ở máy chủ:
/// đoạn văn, đậm/nghiêng/gạch chân, liên kết (mở khi chạm), danh sách, trích dẫn, bảng (dòng ghép bằng " | "), ảnh nhúng `data:`.
/// Bố cục phức tạp của thư quảng cáo được đơn giản hoá; cần bản đầy đủ thì mở thư trên web.
class MailHtmlView extends StatefulWidget {
  final String html;
  final void Function(String url) onLink;

  const MailHtmlView({super.key, required this.html, required this.onLink});

  @override
  State<MailHtmlView> createState() => _MailHtmlViewState();
}

class _MailHtmlViewState extends State<MailHtmlView> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final fragment = html_parser.parseFragment(widget.html);
    final blocks = <Widget>[];
    final base = DefaultTextStyle.of(context).style.copyWith(fontSize: 14, height: 1.45, color: WebPalette.neutral800);
    _blocks(fragment.nodes, base, blocks, 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: blocks);
  }

  static const _blockTags = {'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'ul', 'ol', 'li', 'pre', 'table', 'tr', 'hr', 'section', 'article', 'header', 'footer', 'address', 'center', 'figure', 'details'};

  static final _hiddenStyle = RegExp(r'(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden|max-height\s*:\s*0(?:px)?\s*(?:;|$|!)|opacity\s*:\s*0(?:\.0+)?\s*(?:;|$|!))', caseSensitive: false);

  /// Đoạn thư giấu đi (xem trước của hoá đơn, quảng cáo) thì không hiện.
  static bool _hidden(dom.Node n) => n is dom.Element && _hiddenStyle.hasMatch(n.attributes['style'] ?? '');

  bool _hasBlock(dom.Node n) => n is dom.Element && (_blockTags.contains(n.localName) || n.nodes.any(_hasBlock));

  void _blocks(List<dom.Node> nodes, TextStyle style, List<Widget> out, int depth) {
    final inline = <dom.Node>[];
    void flush() {
      if (inline.isEmpty) return;
      final spans = <InlineSpan>[];
      for (final n in inline) {
        _inline(n, style, spans);
      }
      inline.clear();
      final plain = spans.map((s) => s.toPlainText()).join().trim();
      if (plain.isNotEmpty || spans.any((s) => s is WidgetSpan)) {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 6), child: Text.rich(TextSpan(children: spans, style: style))));
      }
    }

    for (final n in nodes) {
      if (_hidden(n)) continue;
      if (n is dom.Element && _blockTags.contains(n.localName) && n.localName != 'li') {
        flush();
        _block(n, style, out, depth);
      } else if (n is dom.Element && n.localName == 'li') {
        flush();
        _block(n, style, out, depth);
      } else if (n is dom.Element && _hasBlock(n)) {
        flush();
        _blocks(n.nodes, style, out, depth);
      } else {
        inline.add(n);
      }
    }
    flush();
  }

  void _block(dom.Element e, TextStyle style, List<Widget> out, int depth) {
    final tag = e.localName;
    final inner = <Widget>[];
    switch (tag) {
      case 'hr':
        out.add(const Divider(height: 12));
      case 'blockquote':
        _blocks(e.nodes, style.copyWith(color: WebPalette.neutral600), inner, depth + 1);
        out.add(
          Container(
            margin: const EdgeInsets.only(bottom: 6, left: 2),
            padding: const EdgeInsets.only(left: 10),
            decoration: const BoxDecoration(border: Border(left: BorderSide(color: WebPalette.neutral300, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: inner),
          ),
        );
      case 'ul' || 'ol':
        var i = 0;
        for (final li in e.children.where((c) => c.localName == 'li')) {
          i++;
          final item = <Widget>[];
          _blocks(li.nodes, style, item, depth + 1);
          out.add(
            Padding(
              padding: EdgeInsets.only(left: 12.0 * (depth + 1)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tag == 'ol' ? '$i. ' : '• ', style: style),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: item)),
                ],
              ),
            ),
          );
        }
      case 'li':
        _blocks(e.nodes, style, out, depth);
      case 'table':
        for (final tr in e.querySelectorAll('tr')) {
          final cells = tr.children.where((c) => c.localName == 'td' || c.localName == 'th').map((c) => c.text.replaceAll(RegExp(r'\s+'), ' ').trim()).where((t) => t.isNotEmpty).toList();
          if (cells.isEmpty) continue;
          out.add(Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(cells.join('  |  '), style: style)));
        }
      case 'pre':
        out.add(Padding(padding: const EdgeInsets.only(bottom: 6), child: SelectableText(e.text, style: style.copyWith(fontFamily: 'monospace', fontSize: 13))));
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        _blocks(e.nodes, style.copyWith(fontWeight: FontWeight.w700, fontSize: 16), out, depth);
      default:
        _blocks(e.nodes, style, out, depth);
    }
  }

  void _inline(dom.Node n, TextStyle style, List<InlineSpan> out) {
    if (n is dom.Text) {
      final text = n.text.replaceAll(RegExp(r'\s+'), ' ');
      if (text.isNotEmpty) out.add(TextSpan(text: text));
      return;
    }
    if (n is! dom.Element || _hidden(n)) return;
    switch (n.localName) {
      case 'br':
        out.add(const TextSpan(text: '\n'));
      case 'b' || 'strong':
        out.add(TextSpan(style: const TextStyle(fontWeight: FontWeight.w700), children: _children(n, style)));
      case 'i' || 'em':
        out.add(TextSpan(style: const TextStyle(fontStyle: FontStyle.italic), children: _children(n, style)));
      case 'u' || 'ins':
        out.add(TextSpan(style: const TextStyle(decoration: TextDecoration.underline), children: _children(n, style)));
      case 's' || 'strike' || 'del':
        out.add(TextSpan(style: const TextStyle(decoration: TextDecoration.lineThrough), children: _children(n, style)));
      case 'a':
        final href = (n.attributes['href'] ?? '').trim();
        final recognizer = href.isEmpty ? null : (TapGestureRecognizer()..onTap = () => widget.onLink(href));
        if (recognizer != null) _recognizers.add(recognizer);
        out.add(TextSpan(style: const TextStyle(color: WebPalette.info500, decoration: TextDecoration.underline), recognizer: recognizer, children: _children(n, style)));
      case 'img':
        final src = n.attributes['src'] ?? '';
        final data = RegExp(r'^data:image/(?:png|jpe?g|gif|webp|bmp);base64,(.+)$', caseSensitive: false).firstMatch(src);
        if (data != null && src.length < 1500000) {
          try {
            out.add(WidgetSpan(child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 280), child: Image.memory(base64Decode(data.group(1)!), fit: BoxFit.contain))));
            return;
          } catch (_) {}
        }
        final alt = (n.attributes['alt'] ?? '').trim();
        out.add(TextSpan(text: alt.isEmpty ? '[ảnh]' : '[ảnh: $alt]', style: const TextStyle(color: WebPalette.neutral500, fontStyle: FontStyle.italic)));
      default:
        out.addAll(_children(n, style));
    }
  }

  List<InlineSpan> _children(dom.Element e, TextStyle style) {
    final spans = <InlineSpan>[];
    for (final c in e.nodes) {
      _inline(c, style, spans);
    }
    return spans;
  }
}
