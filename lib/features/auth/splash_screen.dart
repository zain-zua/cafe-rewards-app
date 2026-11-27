import 'package:flutter/material.dart';

/// Shown while the app works out who is signed in (Firebase restoring the
/// session and loading the profile). Without it, a signed-in user would
/// see the sign-in screen flash up for a moment on every launch.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
