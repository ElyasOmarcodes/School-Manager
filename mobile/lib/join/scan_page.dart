import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:school_link/school_link.dart';

import '../core/tr.dart';
import 'join_page.dart';

/// د بلنې د پاڼې QR. نور QR (د کارت، د بل شي) پرېږدي — او وايي چې ولې.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController? _camera = Platform.isAndroid
      ? MobileScannerController(formats: const [BarcodeFormat.qrCode])
      : null;
  bool _done = false;
  bool _other = false;

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _seen(BarcodeCapture c) async {
    if (_done) return;
    for (final b in c.barcodes) {
      final link = InviteLink.parse(b.rawValue ?? '');
      if (link == null) {
        if (!_other) setState(() => _other = true);
        continue;
      }
      _done = true;
      await _camera?.stop();
      if (!mounted) return;
      if (!await joinWith(context, link) && mounted) {
        _done = false;
        await _camera?.start();
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: Text(tr('نښه سکین کړئ')),
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      actions: [
        if (_camera case final c?)
          IconButton(
            tooltip: tr('رڼا'),
            onPressed: c.toggleTorch,
            icon: const Icon(Icons.flashlight_on_rounded),
          ),
      ],
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (_camera case final c?)
          MobileScanner(
            controller: c,
            onDetect: _seen,
            errorBuilder: (context, e) => _NoCamera(
              denied: e.errorCode == MobileScannerErrorCode.permissionDenied,
            ),
          )
        else
          const _NoCamera(denied: false),
        IgnorePointer(
          child: Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 28,
          child: SafeArea(
            child: Column(
              children: [
                Text(
                  _other
                      ? tr('دا بل QR دی. د ښوونځي د بلنې پاڼه ونیسئ.')
                      : tr('د پاڼې نښه په چوکاټ کې ونیسئ.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(builder: (_) => const CodePage()),
                  ),
                  child: Text(tr('پر ځای يې کوډ ولیکئ')),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _NoCamera extends StatelessWidget {
  final bool denied;
  const _NoCamera({required this.denied});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Align(
      alignment: const Alignment(0, -0.75),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              denied ? tr('کمرې ته اجازه نشته.') : tr('کمره پرانیستل نه شوه.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            if (denied)
              TextButton(
                onPressed: openAppSettings,
                child: Text(tr('اجازه ورکړئ')),
              ),
          ],
        ),
      ),
    ),
  );
}
