import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme/app_theme.dart';

/// Small in-app WebView used to render the Privacy Policy and Support
/// pages from the store menu.  This is arcade UI — no attribution
/// routing, no push handling.  It just loads and shows a URL.
///
/// Pass [invertColors] when the target page is dark-themed by default
/// but the store requires legible black-on-white text (see Privacy
/// Policy review guidance).  Injects CSS on page load to force it.
class ScrollStage extends StatefulWidget {
  const ScrollStage({
    super.key,
    required this.title,
    required this.url,
    this.invertColors = false,
  });

  final String title;
  final String url;
  final bool invertColors;

  @override
  State<ScrollStage> createState() => _ScrollStageState();
}

class _ScrollStageState extends State<ScrollStage> {
  late final WebViewController _webRef;
  bool _spinning = true;
  bool _errored = false;

  static const String _blackOnWhite = '''
    html, body {
      background: #ffffff !important;
      color: #000000 !important;
    }
    body, body *:not(a):not(button):not(input):not(select):not(textarea) {
      color: #000000 !important;
      background-color: transparent !important;
      text-shadow: none !important;
    }
    a { color: #0645ad !important; }
    header, footer, nav, section, article, aside, main {
      background: #ffffff !important;
    }
  ''';

  Future<void> _paintOverride() async {
    if (!widget.invertColors) return;
    final script = '''
      (function() {
        var id = 'sc-force-bw';
        if (document.getElementById(id)) return;
        var style = document.createElement('style');
        style.id = id;
        style.innerHTML = ${_encodeJsString(_blackOnWhite)};
        (document.head || document.documentElement).appendChild(style);
      })();
    ''';
    try {
      await _webRef.runJavaScript(script);
    } catch (_) {}
  }

  static String _encodeJsString(String value) {
    final escaped = value
        .replaceAll(r'\\', r'\\\\')
        .replaceAll("'", r"\'")
        .replaceAll('\n', r'\n')
        .replaceAll('\r', '');
    return "'$escaped'";
  }

  @override
  void initState() {
    super.initState();
    _webRef = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.invertColors ? Colors.white : AppColors.deepNight)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _spinning = true);
        },
        onPageFinished: (_) async {
          await _paintOverride();
          if (mounted) setState(() => _spinning = false);
        },
        onWebResourceError: (_) {
          if (mounted) {
            setState(() {
              _spinning = false;
              _errored = true;
            });
          }
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.invertColors ? Colors.white : AppColors.deepNight,
      appBar: AppBar(
        backgroundColor: widget.invertColors ? Colors.white : AppColors.deepNight,
        foregroundColor: widget.invertColors ? Colors.black : Colors.white,
        elevation: 0,
        title: Text(widget.title),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _webRef),
          if (_spinning)
            const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.gold),
              ),
            ),
          if (_errored)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Could not load ${widget.title.toLowerCase()}.\nCheck your connection and try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: widget.invertColors ? Colors.black87 : Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
