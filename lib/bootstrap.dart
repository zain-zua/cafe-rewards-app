import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/cafe_config.dart';
import 'providers/cafe_config_provider.dart';

/// Starts the app for one Firebase project ([firebaseOptions]) and one
/// café ([cafeConfig]). Shared by main_dev.dart and main_prod.dart, so
/// they only differ in which project and café they pass in.
Future<void> bootstrap({
  required FirebaseOptions firebaseOptions,
  required CafeConfig cafeConfig,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);

  // Keep a copy of Firestore data on the device (on web too, where it's
  // off by default). This is what lets the customer's QR code and stamp
  // count show without signal, and lets the till queue stamps offline.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
  );

  runApp(
    ProviderScope(
      overrides: [cafeConfigProvider.overrideWithValue(cafeConfig)],
      child: CafeLoyaltyApp(cafeConfig: cafeConfig),
    ),
  );
}
