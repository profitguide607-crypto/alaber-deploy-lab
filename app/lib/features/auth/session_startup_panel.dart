import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/session/session_startup_progress.dart';

/// Visibility only: does not reset providers, steal locks or retry credentials.
class SessionStartupPanel extends StatefulWidget {
  const SessionStartupPanel({
    required this.progress,
    required this.arabic,
    super.key,
  });
  final SessionStartupProgress progress;
  final bool arabic;
  @override
  State<SessionStartupPanel> createState() => _SessionStartupPanelState();
}

class _SessionStartupPanelState extends State<SessionStartupPanel> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.progress,
    builder: (context, _) {
      final ar = widget.arabic;
      final label = widget.progress.step == SessionStartupStep.failed
          ? (ar ? 'تعذر الدخول' : 'Unable to sign in')
          : (ar ? 'جارٍ الدخول…' : 'Signing in…');
      return Semantics(
        liveRegion: true,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(label, key: const ValueKey('session-startup-stage'))],
        ),
      );
    },
  );
}
