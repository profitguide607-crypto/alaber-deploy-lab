import 'package:flutter/material.dart';

import '../application/chat_engine_controller.dart';
import '../domain/chat_engine_contract.dart';
import 'chat_engine_strings.dart';

Color chatThemeColor(String theme) => switch (theme) {
  'white' => Colors.white,
  'mint' => const Color(0xffeff9f2),
  'sand' => const Color(0xfffaf3e6),
  'sky' => const Color(0xffeff6ff),
  'dark' => const Color(0xff182838),
  _ => const Color(0xfffff4f7),
};
Future<void> showChatEngineSettings(
  BuildContext context,
  ChatEngineController engine,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: AnimatedBuilder(
        animation: engine,
        builder: (_, child) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  chatEngineText(context, 'settings'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(chatEngineText(context, 'theme')),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final theme in chatThemes.entries)
                      ChoiceChip(
                        label: Text(chatEngineText(context, theme.key)),
                        selected: engine.preferences['theme'] == theme.key,
                        onSelected: (_) =>
                            engine.savePreferences({'theme': theme.key}),
                      ),
                  ],
                ),
                SwitchListTile(
                  title: Text(chatEngineText(context, 'mute')),
                  value: engine.enabled('muted'),
                  onChanged: (v) => engine.savePreferences({'muted': v}),
                ),
                SwitchListTile(
                  title: Text(chatEngineText(context, 'sound')),
                  value: engine.enabled('sound'),
                  onChanged: (v) => engine.savePreferences({'sound': v}),
                ),
                SwitchListTile(
                  title: Text(chatEngineText(context, 'pin')),
                  value: engine.enabled('pinned'),
                  onChanged: (v) => engine.savePreferences({'pinned': v}),
                ),
                SwitchListTile(
                  title: Text(chatEngineText(context, 'archive')),
                  value: engine.enabled('archived'),
                  onChanged: (v) => engine.savePreferences({'archived': v}),
                ),
                if (engine.repo.canManage)
                  SwitchListTile(
                    title: Text(chatEngineText(context, 'hide')),
                    subtitle: Text(chatEngineText(context, 'hideNote')),
                    value: engine.enabled('hidden'),
                    onChanged: (v) => engine.savePreferences({'hidden': v}),
                  ),
                const Divider(),
                Text(chatEngineText(context, 'retentionNotice')),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                      content: Text(chatEngineText(context, 'retentionNotice')),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d),
                          child: Text(chatEngineText(context, 'understood')),
                        ),
                      ],
                    ),
                  ),
                  child: Text(chatEngineText(context, 'retention')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(chatEngineText(context, 'close')),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
