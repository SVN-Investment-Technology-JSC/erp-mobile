import 'package:html/parser.dart' as html_parser;

/// Tài liệu HTML cho khung đọc thư trên app, cùng quy tắc `mailFrameDocument` của web: CSP chặn mọi script và mọi tải ngoài
/// (ảnh ngoài chỉ khi người dùng bấm "Hiện ảnh"), giữ nguyên định dạng gốc của thư (màu, bảng, nút, đoạn ẩn).
/// Khác web: bỏ `target` của liên kết để chạm liên kết đi qua app (mở ngoài) thay vì đòi mở cửa sổ mới;
/// nội dung bọc trong `#ep-mail` để app đo chiều cao và thu nhỏ thư rộng hơn màn hình.
/// [textSizePercent] phóng chữ theo cỡ chữ của app (iPhone; Android dùng text zoom của WebView nên để 100).
String mailFrameDocument(String html, {required bool allowRemoteImages, int textSizePercent = 100}) {
  final fragment = html_parser.parseFragment(html);
  for (final el in fragment.querySelectorAll('[target]')) {
    el.attributes.remove('target');
  }
  final images = allowRemoteImages ? 'img-src data: https: http:' : 'img-src data:';
  final csp = "default-src 'none'; $images; style-src 'unsafe-inline'; font-src 'none'; frame-src 'none'; form-action 'none'";
  final size = textSizePercent.clamp(50, 300);
  return '<!doctype html><html><head><meta charset="utf-8">'
      '<meta http-equiv="Content-Security-Policy" content="$csp">'
      '<meta name="viewport" content="width=device-width, initial-scale=1">'
      '<style>html,body{margin:0;padding:0;background:#fff;overflow-x:hidden}'
      'body{-webkit-text-size-adjust:$size%;text-size-adjust:$size%}'
      '#ep-mail{padding:2px 0 8px;font:14px/1.5 -apple-system,system-ui,"Segoe UI",Roboto,sans-serif;color:#1e293b;'
      'word-wrap:break-word;overflow-wrap:break-word;transform-origin:0 0}'
      'img,video{max-width:100%;height:auto}img:not([src]){display:none}table{max-width:100%}'
      'blockquote{margin:8px 0 8px 4px;padding-left:10px;border-left:3px solid #cbd5e1;color:#475569}'
      'a{color:#2563eb}pre{white-space:pre-wrap;max-width:100%;overflow-x:auto}</style></head>'
      '<body><div id="ep-mail">${fragment.outerHtml}</div></body></html>';
}

/// Chạy sau khi tài liệu tải xong (do app chèn, không phải script của thư nên CSP không chặn): thư rộng hơn màn hình thì thu nhỏ
/// cho vừa, rồi báo chiều cao qua kênh `EpMail`; đo lại khi ảnh tải xong, khi xoay máy hoặc nội dung đổi cỡ.
const String mailFrameFitScript = r'''
(function(){
  var el=document.getElementById('ep-mail'); if(!el||window.__epMailFit){ if(window.__epMailFit) window.__epMailFit(); return; }
  var last=-1, timer=0;
  function fit(){
    el.style.width=''; el.style.transform='';
    var vw=document.documentElement.clientWidth||window.innerWidth||0, w=el.scrollWidth, s=1;
    if(vw>0&&w>vw+1){ s=vw/w; el.style.width=w+'px'; el.style.transform='scale('+s+')'; }
    var h=Math.ceil(el.offsetHeight*s);
    if(h!==last){ last=h; EpMail.postMessage(String(h)); }
  }
  function later(){ if(timer) return; timer=setTimeout(function(){ timer=0; fit(); }, 60); }
  window.__epMailFit=fit;
  if(window.ResizeObserver){ new ResizeObserver(later).observe(el); }
  window.addEventListener('resize', later);
  window.addEventListener('load', later);
  Array.prototype.forEach.call(document.images, function(i){ if(!i.complete){ i.addEventListener('load', later); i.addEventListener('error', later); } });
  fit();
})();
''';

/// Liên kết được điều hướng ngay trong khung (tài liệu của chính thư, neo `#...`); mọi địa chỉ khác mở ngoài app.
bool mailFrameStaysInside(String url) => url.startsWith('about:');
