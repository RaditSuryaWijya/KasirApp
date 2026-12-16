import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class BarcodeScannerPanel extends StatefulWidget {
  final bool docked;
  final bool paused;
  final String? hintText;
  final VoidCallback onClose;
  final void Function(String code) onCodeDetected;

  const BarcodeScannerPanel({
    super.key,
    required this.docked,
    this.paused = false,
    this.hintText,
    required this.onClose,
    required this.onCodeDetected,
  });

  @override
  State<BarcodeScannerPanel> createState() => _BarcodeScannerPanelState();
}

class _BarcodeScannerPanelState extends State<BarcodeScannerPanel> {
  static const _debounceMs = 1500;
  static const _feedbackChannel = MethodChannel('com.kasirlokal.retail/feedback');
  final Map<String, int> _lastScannedAt = {};
  late final MobileScannerController _controller;
  bool _torchOn = false;
  String? _lastCode;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.code128,
        BarcodeFormat.qrCode,
      ],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDetect(BarcodeCapture capture) {
    if (widget.paused) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      final prev = _lastScannedAt[raw] ?? 0;
      if (now - prev < _debounceMs) continue;
      _lastScannedAt[raw] = now;

      _triggerFeedback();
      setState(() => _lastCode = raw);
      widget.onCodeDetected(raw);
      break;
    }
  }

  void _triggerFeedback() {
    _feedbackChannel.invokeMethod<void>('scanFeedback').catchError((_) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.click);
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.docked ? MediaQuery.of(context).size.height * 0.32 : 340.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: const Color(0xFF0F172A),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.qr_code_scanner, color: Color(0xFF34D399), size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Scan Barcode',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (_lastCode != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _lastCode!,
                        style: const TextStyle(
                          color: Color(0xFF6EE7B7),
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: Icon(
                      _torchOn ? Icons.flash_on : Icons.flash_off,
                      color: _torchOn ? Colors.amber : Colors.white70,
                    ),
                    onPressed: () async {
                      await _controller.toggleTorch();
                      setState(() => _torchOn = !_torchOn);
                    },
                    tooltip: 'Senter',
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: widget.onClose,
                    tooltip: 'Tutup',
                  ),
                ],
              ),
            ),
            SizedBox(
              height: height,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  MobileScanner(
                    controller: _controller,
                    onDetect: _handleDetect,
                    errorBuilder: (context, error, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Kamera tidak dapat dibuka. Pastikan izin kamera sudah aktif.',
                          style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                  // Centered viewfinder bounding box
                  IgnorePointer(
                    child: Container(
                      width: 240,
                      height: 120,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: widget.paused ? Colors.white38 : const Color(0xFF10B981),
                          width: 2.5,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                widget.hintText ??
                    (widget.paused
                        ? 'Scanner dijeda — lengkapi data produk'
                        : 'Silakan scan barcode produk'),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showBarcodeScannerModal(
  BuildContext context, {
  required void Function(String code) onCodeDetected,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.transparent,
      child: BarcodeScannerPanel(
        docked: false,
        onClose: () => Navigator.of(ctx).pop(),
        onCodeDetected: (code) {
          onCodeDetected(code);
          Navigator.of(ctx).pop();
        },
      ),
    ),
  );
}
