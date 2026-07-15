import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme/app_theme.dart';

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({
    super.key,
    required this.title,
    required this.url,
    this.forceBlackOnWhite = false,
  });

  final String title;
  final String url;
  final bool forceBlackOnWhite;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _hasError = false;

  static const String _blackOnWhiteCss = '''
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
    h1, h2, h3, h4, h5, h6, p, li, span, div, td, th, strong, em, b, i, u {
      color: #000000 !important;
    }
    header, footer, nav, section, article, aside, main {
      background: #ffffff !important;
    }
  ''';

  Future<void> _injectStyle() async {
    if (!widget.forceBlackOnWhite) return;
    final script = '''
      (function() {
        var id = 'sc-force-bw';
        if (document.getElementById(id)) return;
        var style = document.createElement('style');
        style.id = id;
        style.innerHTML = ${_toJsString(_blackOnWhiteCss)};
        (document.head || document.documentElement).appendChild(style);
      })();
    ''';
    try {
      await _controller.runJavaScript(script);
    } catch (_) {}
  }

  static String _toJsString(String value) {
    final escaped = value
        .replaceAll(r'\', r'\\')
        .replaceAll("'", r"\'")
        .replaceAll('\n', r'\n')
        .replaceAll('\r', '');
    return "'$escaped'";
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(
          widget.forceBlackOnWhite ? Colors.white : AppColors.deepNight)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) async {
            await _injectStyle();
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (_) {
            if (mounted) {
              setState(() {
                _loading = false;
                _hasError = true;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          widget.forceBlackOnWhite ? Colors.white : AppColors.deepNight,
      appBar: AppBar(
        backgroundColor: AppColors.deepNight,
        elevation: 0,
        title: Text(
          widget.title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        shape: const Border(
          bottom: BorderSide(color: AppColors.gold, width: 1.2),
        ),
      ),
      body: Stack(
        children: [
          if (!_hasError) WebViewWidget(controller: _controller),
          if (_hasError)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.wifi_off_rounded,
                        color: widget.forceBlackOnWhite
                            ? Colors.black
                            : Colors.white,
                        size: 56),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load page',
                      style: TextStyle(
                        color: widget.forceBlackOnWhite
                            ? Colors.black
                            : Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.url,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: (widget.forceBlackOnWhite
                                ? Colors.black
                                : Colors.white)
                            .withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _hasError = false;
                          _loading = true;
                        });
                        _controller.loadRequest(Uri.parse(widget.url));
                      },
                      icon: const Icon(Icons.refresh, color: AppColors.gold),
                      label: Text('Retry',
                          style: TextStyle(
                              color: widget.forceBlackOnWhite
                                  ? Colors.black
                                  : Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
          if (_loading && !_hasError)
            const Center(
              child: CircularProgressIndicator(color: AppColors.gold),
            ),
        ],
      ),
    );
  }
}
