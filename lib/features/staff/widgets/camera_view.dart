import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Builds the live camera view. [onScanned] gets the text inside each QR
/// code the camera sees.
typedef CameraViewBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onScanned);

/// The camera, behind a provider: the real one needs a phone or tablet,
/// so widget tests override this with a fake that "scans" on a tap.
final cameraViewProvider = Provider<CameraViewBuilder>(
  (ref) =>
      (context, onScanned) => _QrCameraView(onScanned: onScanned),
);

class _QrCameraView extends StatefulWidget {
  const _QrCameraView({required this.onScanned});

  final ValueChanged<String> onScanned;

  @override
  State<_QrCameraView> createState() => _QrCameraViewState();
}

class _QrCameraViewState extends State<_QrCameraView> {
  // QR codes only (faster, and no accidental barcode reads), and each code
  // reported once rather than many times a second while it's in view.
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          final value = barcode.rawValue;
          if (value != null) widget.onScanned(value);
        }
      },
      errorBuilder: (context, error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            "Can't use the camera (${error.errorCode.name}). "
            'Allow camera access, or type the code below.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }
}
