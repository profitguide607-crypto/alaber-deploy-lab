import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../application/chat_engine_controller.dart';
import 'chat_voice.dart';
import 'chat_engine_strings.dart';

class ChatEngineComposer extends StatelessWidget {
  const ChatEngineComposer({
    required this.engine,
    required this.roomId,
    required this.local,
    required this.uploadBusy,
    required this.onAttach,
    required this.onVoice,
    super.key,
  });

  final ChatEngineController engine;
  final String roomId;
  final bool local, uploadBusy;
  final VoidCallback onAttach;
  final Future<void> Function(XFile file, List<double> wave) onVoice;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!local)
                IconButton(
                  tooltip: chatEngineText(context, 'attach'),
                  onPressed: uploadBusy || engine.sending ? null : onAttach,
                  icon: Icon(
                    uploadBusy ? Icons.hourglass_top : Icons.attach_file,
                  ),
                ),
              Expanded(
                child: TextField(
                  controller: engine.input,
                  style: const TextStyle(fontFamilyFallback: ['ChatEmoji']),
                  enabled: engine.live && !engine.sending,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 4000,
                  decoration: InputDecoration(
                    hintText: chatEngineText(context, 'input'),
                    counterText: '',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => engine.transport.typingEngine(roomId, true),
                  onSubmitted: (_) => engine.send(),
                ),
              ),
              if (!local)
                VoiceRecorderButton(onRecorded: onVoice),
              IconButton.filled(
                tooltip: chatEngineText(context, 'send'),
                onPressed: engine.live && !engine.sending
                    ? () => engine.send()
                    : null,
                icon: Icon(
                  engine.sending ? Icons.hourglass_empty : Icons.send_rounded,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
