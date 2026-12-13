import 'dart:async';

import 'package:flutter/material.dart';

/// Compile-time UI-only flag. No storage/network/provider/authority effects.
/// When absent, app_root passes its original null MaterialApp builder.
const previewEnabled = bool.fromEnvironment('PREVIEW', defaultValue: false);

/// إشعار صغير يظهر أسفل الشاشة ثم يختفي تلقائيًا — لا يحجب المعاينة.
class PreviewNotice extends StatefulWidget {
  const PreviewNotice({required this.child, super.key});

  final Widget child;

  @override
  State<PreviewNotice> createState() => _PreviewNoticeState();
}

class _PreviewNoticeState extends State<PreviewNotice> {
  static const _showDuration = Duration(seconds: 4);
  bool _visible = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_showDuration, () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_visible)
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: IgnorePointer(
            child: Semantics(
              container: true,
              liveRegion: true,
              label: 'Preview — Not Production',
              child: Material(
                color: const Color(0xffffe3a0),
                elevation: 4,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    'نسخة معاينة غير إنتاجية',
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: Color(0xff3d2500),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
