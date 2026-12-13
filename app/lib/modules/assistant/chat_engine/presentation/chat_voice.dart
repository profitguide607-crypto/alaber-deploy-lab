import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart';
import 'package:app/core/widgets/status_snack.dart';

class VoiceRecorderButton extends StatefulWidget {
  const VoiceRecorderButton({required this.onRecorded, super.key});
  final Future<void> Function(XFile file, List<double> waveform) onRecorded;
  @override
  State<VoiceRecorderButton> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorderButton> {
  final recorder = AudioRecorder();
  Timer? timer;
  bool recording = false, cancel = false, starting = false, released = false;
  final samples = <double>[];
  Future<void> start() async {
    if (starting || recording) return;
    starting = true;
    released = false;
    cancel = false;
    samples.clear();
    try {
      if (!await recorder.hasPermission()) return;
      final path = kIsWeb
          ? 'alaber-voice.webm'
          : '${(await getTemporaryDirectory()).path}/alaber-voice-${DateTime.now().microsecondsSinceEpoch}.wav';
      await recorder.start(
        RecordConfig(
          encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted || released) {
        await recorder.cancel();
        return;
      }
      setState(() => recording = true);
      timer = Timer.periodic(const Duration(milliseconds: 200), (_) async {
        if (!mounted || !recording) return;
        final a = await recorder.getAmplitude();
        if (!mounted) return;
        setState(() {
          samples.add(((a.current + 60) / 60).clamp(0, 1));
          if (samples.length > 96) samples.removeAt(0);
        });
      });
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر التسجيل. تحقق من صلاحية الميكروفون واتصال HTTPS.',);
      }
    } finally {
      starting = false;
    }
  }

  Future<void> stop() async {
    released = true;
    timer?.cancel();
    if (!recording) return;
    setState(() => recording = false);
    if (cancel) {
      await recorder.cancel();
      return;
    }
    final path = await recorder.stop();
    if (path != null && mounted) {
      await widget.onRecorded(XFile(path), List.of(samples));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(recorder.cancel());
    unawaited(recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => GestureDetector(
    onLongPressStart: (_) => start(),
    onLongPressMoveUpdate: (d) {
      if (d.offsetFromOrigin.dx.abs() > 90) cancel = true;
    },
    onLongPressEnd: (_) => stop(),
    child: Tooltip(
      message: recording
          ? 'اسحب للإلغاء ثم ارفع إصبعك'
          : 'اضغط مطولًا لتسجيل رسالة صوتية',
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: recording ? Colors.red.shade100 : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: recording
            ? SizedBox(
                width: 90,
                height: 28,
                child: CustomPaint(painter: VoiceBars(List.of(samples))),
              )
            : const Icon(Icons.mic_none),
      ),
    ),
  );
}

class VoiceBars extends CustomPainter {
  VoiceBars(this.values);
  final List<double> values;
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()
      ..color = const Color(0xff174d7b)
      ..strokeWidth = 2;
    for (var i = 0; i < values.length; i++) {
      final x = (i + 0.5) * size.width / (values.isEmpty ? 1 : values.length),
          h = values[i].clamp(0.05, 1) * size.height;
      c.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant VoiceBars old) =>
      !listEquals(old.values, values);
}

class LocalVoicePlayer extends StatefulWidget {
  const LocalVoicePlayer({
    required this.bytesLoader,
    required this.mime,
    this.waveform = const [],
    super.key,
  });
  final Future<List<int>> Function() bytesLoader;
  final String mime;
  final List<double> waveform;
  @override
  State<LocalVoicePlayer> createState() => _LocalVoicePlayerState();
}

class _LocalVoicePlayerState extends State<LocalVoicePlayer> {
  final player = AudioPlayer();
  double speed = 1;
  bool loaded = false, busy = false;
  Future<void> play() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (!loaded) {
        final data = await widget.bytesLoader();
        await player.setUrl(
          Uri.dataFromBytes(data, mimeType: widget.mime).toString(),
        );
        loaded = true;
      }
      if (player.playing) {
        await player.pause();
      } else {
        if (player.processingState == ProcessingState.completed) {
          await player.seek(Duration.zero);
        }
        unawaited(player.play());
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر تشغيل الملف الصوتي.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'تشغيل أو إيقاف الصوت',
        onPressed: play,
        icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
      ),
      SizedBox(
        width: 90,
        height: 24,
        child: CustomPaint(painter: VoiceBars(widget.waveform)),
      ),
      TextButton(
        onPressed: () {
          setState(
            () => speed = speed == 1
                ? 1.5
                : speed == 1.5
                ? 2
                : 1,
          );
          player.setSpeed(speed);
        },
        child: Text('${speed}x'),
      ),
    ],
  );
}
