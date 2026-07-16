import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/device_agent.dart';
import '../core/flare_push.dart';
import '../core/link_sensor.dart';
import '../core/storm_lens.dart';
import '../core/vault_store.dart';
import 'tempest_stage.dart';

/// Warm the WebView engine before we mount it — kept as a top-level
/// function so callers can `await portal.loadLibrary()` + this in one
/// place before pushing the widget.
Future<void> primePortalEngine() async {
  // Instantiating a controller from a hot cache costs less than doing
  // it inside the widget's initState the first time.  We throw it
  // away — WebViewPlatform stays initialised.
  try {
    WebViewController();
  } catch (_) {}
}

/// Portal — the full-screen WebView shell that renders the URL the
/// backend hands us.  Handles orientation, push-tap re-loads, file
/// upload, connectivity monitoring, redirect-loop recovery, safe-area
/// suppression, and the native-error-page cover trick.
class PortalStage extends StatefulWidget {
  const PortalStage({
    super.key,
    required this.landingUrl,
    required this.vault,
    required this.push,
    required this.sensor,
  });

  final String landingUrl;
  final VaultStore vault;
  final FlarePush push;
  final LinkSensor sensor;

  @override
  State<PortalStage> createState() => _PortalStageState();
}

class _PortalStageState extends State<PortalStage>
    with WidgetsBindingObserver {
  late final WebViewController _web;

  bool _spinning = true;
  bool _errored = false;
  bool _offlineRouted = false;

  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _offlineDebounce;

  String? _mainFrameCurrent;

  /// Last URL that produced a clean `onPageFinished` (no intervening
  /// error).  Used as the resume URL when connectivity drops → tempest
  /// → retry so the user lands back on the exact page they were on,
  /// not the original landing.
  String? _lastLoadedUrl;

  int _redirectStrikes = 0;

  /// True once the first successful main-frame `onPageFinished` fires
  /// without an intervening `onWebResourceError`.  Answers the "did
  /// they reach the offer at all?" question in Clarity.
  bool _offerReached = false;

  /// Per-navigation flag reset on `onPageStarted`.  If a
  /// main-frame error interrupts a load, we set this so
  /// `onPageFinished` does not falsely mark the offer as reached.
  bool _pageHadError = false;

  // Previous handler so we can restore rather than null it out on
  // dispose.  See gray_part_pitfalls §12 — nulling loses warm taps
  // forever if the user ever leaves the WebView.
  void Function(String url)? _priorFreshLink;

  /// Enter a "chromeless but stable" system UI state:
  ///   * status bar hidden (immersive-looking full-bleed WebView);
  ///   * navigation bar always drawn (transparent) — critical on
  ///     3-button navigation phones, where `immersiveSticky` would
  ///     force-restore the tall nav bar the moment an input got focus,
  ///     making the WebView layout jump.  Keeping the nav bar always
  ///     present means its geometry never changes when the keyboard
  ///     opens, so the WebView height stays constant.
  void _applyImmersive() {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: const [SystemUiOverlay.bottom],
    );
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _applyImmersive();
      StormLens.event('web_foreground');
    } else if (state == AppLifecycleState.paused) {
      // "paused inside the WebView" is the clearest drop-off marker;
      // combine with `last_screen` in the dashboard to find users who
      // bailed on the offer.
      StormLens.event('web_background');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    StormLens.screen('web');
    StormLens.event('web_open');

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _applyImmersive();

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(wire.userAgent)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (!mounted) return;
          _pageHadError = false;
          setState(() {
            _errored = false;
            _spinning = true;
          });
        },
        onPageFinished: (url) {
          if (!mounted) return;
          // Latch: if onWebResourceError already fired for this
          // navigation, don't lift the loader — otherwise the native
          // error page peeks out for ~300 ms before we push the
          // TempestStage on top.
          if (_errored) return;
          _lastLoadedUrl = url;
          setState(() => _spinning = false);
          _redirectStrikes = 0;
          _installSafeAreaKill();
          _installKeyboardScrollFix();
          _installLensProbe();
          _trackWebPage(url);
        },
        onWebResourceError: _handleWebError,
        onNavigationRequest: _handleNav,
      ))
      ..addJavaScriptChannel(
        'StormBeacon',
        onMessageReceived: (msg) => _onWebSignal(msg.message),
      )
      ..enableZoom(false);

    _configureAndroid();
    _web.loadRequest(Uri.parse(widget.landingUrl));

    // Keep whatever fresh-link handler the shell registered so we can
    // fall back to it after our own tear-down (see gray-part pitfalls
    // §12).  Then install our own handler that navigates the current
    // WebView instead of pushing a new route.
    _priorFreshLink = widget.push.onFreshLink;
    widget.push.onFreshLink = (raw) {
      final sanitised = sanitisePushUrl(raw);
      if (sanitised == null) return;
      if (mounted) _web.loadRequest(sanitised);
    };

    _connSub = widget.sensor.statusStream.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (!offline) {
        _offlineDebounce?.cancel();
        // Connectivity is back: FCM may have failed to boot during a
        // no-network cold start (deep-link install with airplane mode
        // on).  Retry the ignition so push subscriptions come alive
        // in the same session — without this, notifications would
        // stay dead until the next full app relaunch.
        unawaited(widget.push.retryIgniteIfNeeded());
        return;
      }
      _offlineDebounce?.cancel();
      // Absorb the ~500 ms VPN interface flicker before showing the
      // tempest.  Real disconnects survive the wait; VPN toggles do not.
      _offlineDebounce = Timer(const Duration(milliseconds: 700), _routeToTempest);
    });
  }

  void _configureAndroid() {
    if (!Platform.isAndroid) return;
    if (_web.platform is! AndroidWebViewController) return;
    final ctrl = _web.platform as AndroidWebViewController;

    ctrl.setMediaPlaybackRequiresUserGesture(false);
    ctrl.setOnShowFileSelector(_pickFilesForWeb);

    final cookies = AndroidWebViewCookieManager(
      AndroidWebViewCookieManagerCreationParams
          .fromPlatformWebViewCookieManagerCreationParams(
        const PlatformWebViewCookieManagerCreationParams(),
      ),
    );
    cookies.setAcceptThirdPartyCookies(ctrl, true);
  }

  Future<List<String>> _pickFilesForWeb(FileSelectorParams params) async {
    try {
      // FilePicker.platform (not the static shortcut) is the supported
      // instance form across 5.x-8.x releases.
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: params.mode == FileSelectorMode.openMultiple,
        type: FileType.any,
      );
      if (result == null) return const <String>[];
      return result.files
          .where((f) => f.path != null)
          .map((f) => Uri.file(f.path!).toString())
          .toList();
    } catch (_) {
      return const <String>[];
    }
  }

  NavigationDecision _handleNav(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;

    const inline = <String>{'http', 'https', 'about', 'data', 'blob'};
    if (inline.contains(uri.scheme)) {
      if (request.isMainFrame) _mainFrameCurrent = request.url;
      return NavigationDecision.navigate;
    }

    // Custom-scheme hand-off (payment intents, banking apps, wallets).
    // Track before delegating so the funnel captures the intent even
    // if the external app fails to open.
    StormLens.event('web_external');
    StormLens.tag('web_external_scheme', uri.scheme);
    _spawnExternal(uri);
    return NavigationDecision.prevent;
  }

  Future<void> _spawnExternal(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _handleWebError(WebResourceError err) {
    // A `null` isForMainFrame on some vendor WebView builds must be
    // treated as "main frame" — otherwise the recovery path is skipped
    // for the very device families that hit these errors most often.
    if (err.isForMainFrame == false) return;

    _pageHadError = true;
    final reason = _classifyWebError(err);
    final failedUrl = _mainFrameCurrent ?? widget.landingUrl;
    final host = Uri.tryParse(failedUrl)?.host ?? '';
    StormLens.event('web_error');
    StormLens.tag('web_error_reason', reason);
    StormLens.tag('web_last_error', '${err.errorCode}:${err.description}');
    if (host.isNotEmpty) StormLens.tag('web_error_host', host);
    if (!_offerReached) {
      StormLens.event('web_offer_unreachable');
      StormLens.tag('offer_reached', 'false');
      StormLens.tag('offer_unreachable_reason', reason);
    } else {
      StormLens.event('web_error_after_load');
    }

    final blurb = err.description.toLowerCase();
    final tooManyRedirects = blurb.contains('too_many_redirects') ||
        blurb.contains('too many redirects') ||
        err.errorCode == -1007 ||
        err.errorCode == -9;
    if (tooManyRedirects && _mainFrameCurrent != null && _redirectStrikes < 3) {
      _redirectStrikes++;
      _web.loadRequest(Uri.parse(_mainFrameCurrent!));
      return;
    }

    if (mounted) {
      setState(() {
        _errored = true;
        _spinning = true;
      });
    }

    final isDnsOrDisconnect = blurb.contains('name_not_resolved') ||
        blurb.contains('err_name_not_resolved') ||
        blurb.contains('internet_disconnected') ||
        blurb.contains('network_changed') ||
        blurb.contains('address_unreachable') ||
        blurb.contains('connection_refused') ||
        blurb.contains('connection_reset') ||
        blurb.contains('connection_timed_out') ||
        err.errorCode == -2 || // ERR_FAILED
        err.errorCode == -6 || // ERR_CONNECTION_CLOSED
        err.errorCode == -7 || // ERR_CONNECTION_RESET
        err.errorCode == -21 || // ERR_NETWORK_CHANGED
        err.errorCode == -105 || // ERR_NAME_NOT_RESOLVED
        err.errorCode == -106 || // ERR_INTERNET_DISCONNECTED
        err.errorCode == -109 || // ERR_ADDRESS_UNREACHABLE
        err.errorCode == -118; // ERR_CONNECTION_TIMED_OUT

    if (isDnsOrDisconnect) {
      _routeToTempest();
    } else {
      _confirmThenRouteToTempest();
    }
  }

  Future<void> _confirmThenRouteToTempest() async {
    if (_offlineRouted || !mounted) return;
    final alive = await widget.sensor.isReachable();
    if (alive || !mounted) return;
    _routeToTempest();
  }

  void _routeToTempest() {
    if (_offlineRouted || !mounted) return;
    _offlineRouted = true;

    // Prefer the last URL the WebView actually finished loading, then
    // the URL the main frame was navigating toward when we lost the
    // connection, and finally the original landing URL as the ultimate
    // fallback.  This keeps the user on the same page across
    // disconnect → offline → reconnect instead of being kicked back
    // to the entry point.
    final resumeUrl =
        _lastLoadedUrl ?? _mainFrameCurrent ?? widget.landingUrl;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TempestStage(
          resumeBuilder: (_) => PortalStage(
            landingUrl: resumeUrl,
            vault: widget.vault,
            push: widget.push,
            sensor: widget.sensor,
          ),
        ),
      ),
    );
  }

  // ── Funnel tracking helpers ──────────────────────────────────────────

  static final RegExp _depositRx = RegExp(
    r'(deposit|cashier|top.?up|replenish|payment|checkout|wallet|пополн|депозит|касс|оплат|внести|платеж)',
    caseSensitive: false,
  );
  static final RegExp _registerRx = RegExp(
    r'(sign.?up|regist|create.?account|onboarding|регистрац|зарегистр)',
    caseSensitive: false,
  );
  static final RegExp _loginRx = RegExp(
    r'(sign.?in|log.?in|log.?on|/auth\b|authoriz|войти|вход|авториз)',
    caseSensitive: false,
  );

  /// Emit a per-navigation event + screen label, and — once — mark
  /// the offer as reached.  Called from `onPageFinished` only after
  /// the error latch is clear.
  void _trackWebPage(String url) {
    final uri = Uri.tryParse(url);
    final label = uri == null ? url : '${uri.host}${uri.path}';
    StormLens.screenName('web:$label');
    StormLens.event('web_page');
    StormLens.tag('web_last_url', url);
    if (!_offerReached && !_pageHadError) {
      _offerReached = true;
      StormLens.event('web_offer_reached');
      StormLens.tag('offer_reached', 'true');
      if (uri != null && uri.host.isNotEmpty) {
        StormLens.tag('offer_host', uri.host);
      }
    }
    if (_depositRx.hasMatch(url)) {
      StormLens.event('web_cashier_page');
      StormLens.tag('reached_cashier', 'true');
    }
    _trackAuthPage(url);
  }

  void _trackAuthPage(String urlOrPath) {
    if (_registerRx.hasMatch(urlOrPath)) {
      StormLens.event('web_register_page');
      StormLens.tag('reached_register', 'true');
    } else if (_loginRx.hasMatch(urlOrPath)) {
      StormLens.event('web_login_page');
      StormLens.tag('reached_login', 'true');
    }
  }

  String _classifyWebError(WebResourceError err) {
    final d = err.description.toLowerCase();
    final c = err.errorCode;
    if (d.contains('connection_refused') || d.contains('connection refused')) {
      return 'connection_refused';
    }
    if (d.contains('too_many_redirects') || d.contains('too many redirects')) {
      return 'redirect_loop';
    }
    if (d.contains('name_not_resolved') ||
        d.contains('address_unreachable') ||
        d.contains('unknownhost') ||
        c == -2) {
      return 'dns_unresolved';
    }
    if (d.contains('timed out') || d.contains('timeout') || c == -8) {
      return 'timeout';
    }
    if (d.contains('internet_disconnected') ||
        d.contains('network_changed') ||
        c == -6) {
      return 'no_network';
    }
    if (d.contains('connection_reset')) return 'connection_reset';
    if (d.contains('connection_closed') || d.contains('empty_response')) {
      return 'connection_closed';
    }
    if (d.contains('ssl') || d.contains('cert') || c == -11) return 'ssl_error';
    if (d.contains('blocked')) return 'blocked';
    return 'other';
  }

  /// In-page probe that reports SPA route changes, deposit/register/
  /// login clicks, and auth form submits.  The probe self-guards with
  /// `window.__stormBeacon` so re-injection on every `onPageFinished`
  /// is a no-op.
  void _installLensProbe() {
    _web.runJavaScript(r'''
(function(){
  if (window.__stormBeacon) return; window.__stormBeacon = true;
  function send(t){ try { StormBeacon.postMessage(t); } catch(e){} }
  var DEP=/(deposit|cashier|top.?up|add funds|replenish|payment|pay now|checkout|withdraw|пополн|депозит|касс|оплат|внести|вывод|платеж)/i;
  var REG=/(sign.?up|regist|create.?account|регистрац|зарегистр)/i;
  var LOG=/(sign.?in|log.?in|log.?on|войти|вход|авториз)/i;
  var lastPath='';
  function reportPath(){
    var p=location.pathname+location.search;
    if(p!==lastPath){ lastPath=p; send('path:'+p); }
  }
  reportPath();
  ['pushState','replaceState'].forEach(function(fn){
    var o=history[fn];
    history[fn]=function(){ var r=o.apply(this,arguments); setTimeout(reportPath,60); return r; };
  });
  window.addEventListener('popstate',function(){ setTimeout(reportPath,60); });
  document.addEventListener('click',function(e){
    try{ var el=e.target;
      for(var i=0;i<4 && el;i++){
        var t=((el.innerText||el.value||(el.getAttribute && el.getAttribute('aria-label'))||'')+'').trim();
        if(t){
          if(DEP.test(t)){ send('deposit_click:'+t.slice(0,60)); return; }
          if(REG.test(t)){ send('register_click:'+t.slice(0,60)); return; }
          if(LOG.test(t)){ send('login_click:'+t.slice(0,60)); return; }
        }
        el=el.parentElement;
      }
    }catch(x){}
  },true);
  document.addEventListener('submit',function(e){
    try{ var f=e.target;
      var pw=f.querySelectorAll?f.querySelectorAll('input[type="password"]'):[];
      var blob=((f.innerText||'')+' '+(f.getAttribute('action')||'')+' '+(f.className||''));
      var confirm=f.querySelector && (f.querySelector('input[name*="confirm" i]') || f.querySelector('input[name*="repeat" i]'));
      if(pw && pw.length>=2){ send('auth_submit:register'); return; }
      if(pw && pw.length===1){ send('auth_submit:'+((confirm||REG.test(blob))?'register':'login')); return; }
      if(REG.test(blob)){ send('auth_submit:register'); return; }
      if(LOG.test(blob)){ send('auth_submit:login'); return; }
      send('form_submit');
    }catch(x){ send('form_submit'); }
  },true);
})();
''');
  }

  void _onWebSignal(String raw) {
    final i = raw.indexOf(':');
    final type = i < 0 ? raw : raw.substring(0, i);
    final data = i < 0 ? '' : raw.substring(i + 1);
    switch (type) {
      case 'path':
        StormLens.event('web_spa_route');
        StormLens.tag('web_last_path', data);
        if (_depositRx.hasMatch(data)) {
          StormLens.event('web_cashier_page');
          StormLens.tag('reached_cashier', 'true');
        }
        _trackAuthPage(data);
        break;
      case 'deposit_click':
        StormLens.event('web_deposit_click');
        StormLens.tag('deposit_intent', 'true');
        if (data.isNotEmpty) StormLens.tag('deposit_label', data);
        break;
      case 'register_click':
        StormLens.event('web_register_click');
        StormLens.tag('register_intent', 'true');
        break;
      case 'login_click':
        StormLens.event('web_login_click');
        StormLens.tag('login_intent', 'true');
        break;
      case 'auth_submit':
        if (data == 'register') {
          StormLens.event('web_register_submit');
          StormLens.tag('attempted_register', 'true');
        } else {
          StormLens.event('web_login_submit');
          StormLens.tag('attempted_login', 'true');
        }
        break;
      case 'form_submit':
        StormLens.event('web_form_submit');
        break;
    }
  }

  void _installKeyboardScrollFix() {
    // Uses `behavior: auto` (never `smooth`) and a single 350 ms
    // delayed scroll — the two-animator conflict described in
    // android_gray_guide bug #3 never fires.
    _web.runJavaScript('''
(function() {
  if (window.__scKbFix) return;
  window.__scKbFix = true;

  function isInput(el) {
    return el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable);
  }

  function doScroll() {
    var el = document.activeElement;
    if (!isInput(el)) return;
    var vp = window.visualViewport;
    if (vp) {
      var rect = el.getBoundingClientRect();
      var vpBottom = vp.offsetTop + vp.height;
      if (rect.bottom > vpBottom - 20 || rect.top < vp.offsetTop) {
        el.scrollIntoView({ behavior: 'auto', block: 'nearest' });
      }
    } else {
      el.scrollIntoView({ behavior: 'auto', block: 'nearest' });
    }
  }

  document.addEventListener('focusin', function(e) {
    if (isInput(e.target)) setTimeout(doScroll, 350);
  });

  if (window.visualViewport) {
    var prevH = window.visualViewport.height;
    window.visualViewport.addEventListener('resize', function() {
      var h = window.visualViewport.height;
      if (h < prevH) setTimeout(doScroll, 120);
      prevH = h;
    });
  }
})();
''');
  }

  void _installSafeAreaKill() {
    // Suppress `--safe-area-inset-*` CSS variables and fix viewport
    // meta.  The `setInterval` guard skips execution while the
    // keyboard is open so the WebView doesn't relayout mid-animation.
    _web.runJavaScript(r'''
(function() {
  if (window.__scSaKill) return;
  window.__scSaKill = true;

  var CSS_ID = '__scSaKill';
  var CSS_TEXT =
    ':root{' +
      '--safe-area-inset-top:0px!important;' +
      '--safe-area-inset-right:0px!important;' +
      '--safe-area-inset-bottom:0px!important;' +
      '--safe-area-inset-left:0px!important;' +
      '--sat:0px!important;--sar:0px!important;' +
      '--sab:0px!important;--sal:0px!important;' +
      '--safe-top:0px!important;--safe-right:0px!important;' +
      '--safe-bottom:0px!important;--safe-left:0px!important;' +
    '}';

  function kbOpen() {
    if (!window.visualViewport) return false;
    return window.visualViewport.height < window.innerHeight * 0.75;
  }

  function apply() {
    if (kbOpen()) return;
    var head = document.head || document.documentElement;
    if (!head) return;
    var m = document.querySelector('meta[name="viewport"]');
    if (m && !/viewport-fit\s*=\s*contain/i.test(m.getAttribute('content') || '')) {
      var c = (m.getAttribute('content') || '')
        .replace(/,?\s*viewport-fit\s*=\s*\w+/ig, '').trim();
      m.setAttribute('content', c + (c ? ', ' : '') + 'viewport-fit=contain');
    }
    var s = document.getElementById(CSS_ID);
    if (!s) {
      s = document.createElement('style');
      s.id = CSS_ID;
      head.appendChild(s);
    }
    if (s.textContent !== CSS_TEXT) s.textContent = CSS_TEXT;
    if (head.lastElementChild !== s) head.appendChild(s);
  }

  apply();

  ['pushState', 'replaceState'].forEach(function(fn) {
    var orig = history[fn];
    history[fn] = function() {
      var r = orig.apply(this, arguments);
      setTimeout(apply, 80);
      setTimeout(apply, 400);
      return r;
    };
  });
  window.addEventListener('popstate', function() { setTimeout(apply, 80); });
  setInterval(apply, 2500);
})();
''');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connSub?.cancel();
    _offlineDebounce?.cancel();
    // Restore the previous fresh-link handler instead of clearing it,
    // so warm push taps after we leave the portal still reach the
    // shell-level fallback.
    widget.push.onFreshLink = _priorFreshLink;

    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<bool> _onBack() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // viewPadding is the *raw* system-bar / notch inset — it does NOT
    // shrink when the keyboard opens (unlike `padding`, which folds
    // the IME inset in).  Using it as the WebView padding means the
    // reserved area for status/nav bar and camera notch stays
    // constant across keyboard state, so the WebView height never
    // jumps.  This is the single mechanism that keeps 3-button
    // navigation devices from jittering on input focus.
    final viewPadding = MediaQuery.viewPaddingOf(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // CRITICAL: keep false so the Android windowSoftInputMode
        // adjustResize is the sole resizer.  Two resizers → keyboard
        // jitter.
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: viewPadding,
              child: WebViewWidget(controller: _web),
            ),
            if (_spinning)
              const Positioned.fill(
                child: ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color(0xFF43A2FF),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
