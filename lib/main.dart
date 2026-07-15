import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/attribution_bridge.dart';
import 'core/device_agent.dart';
import 'core/flare_push.dart';
import 'core/link_sensor.dart';
import 'core/portal_gateway.dart';
import 'core/storm_lens.dart';
import 'core/vault_store.dart';
import 'stormcrown_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase + App Check.  Wrapped in try/catch so users on a
  // placeholder google-services.json can still boot the arcade — the
  // gray flow simply degrades to organic in that state.
  try {
    await Firebase.initializeApp();
    await FirebaseAppCheck.instance.activate(
      androidProvider:
          kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
    );
  } catch (_) {
    // No Firebase — attribution / push stay disabled, arcade still works.
  }

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.black,
    ),
  );

  // Instantiate the outbound HTTP client (with real-device UA) once
  // and stash it in the module-level `wire` handle used by every
  // service that speaks HTTP.
  wire = await DeviceAgentClient.forge();

  final vault = await VaultStore.open();
  final sensor = LinkSensor();
  final bridge = AttributionBridge();
  final gateway = PortalGateway(vault);
  final push = FlarePush(vault);

  // ClarityWidget must sit ABOVE StormCrownShell so replay captures
  // every native surface (herald, spark, portal, tempest, arcade) from
  // the very first frame.  Config comes from the crash-safe facade so
  // a stale/missing project id still boots the app.
  runApp(ClarityWidget(
    clarityConfig: StormLens.config,
    app: StormCrownShell(
      vault: vault,
      sensor: sensor,
      bridge: bridge,
      gateway: gateway,
      push: push,
    ),
  ));
}
