import 'package:flutter/material.dart';

import 'connect_strings.dart';
import 'connect_models.dart';

class ConnectOptionalKnowledgeFields extends StatelessWidget {
  const ConnectOptionalKnowledgeFields({
    required this.storefrontUrl,
    required this.appDownloadUrl,
    required this.customPrompt,
    required this.strings,
    super.key,
  });

  final TextEditingController storefrontUrl;
  final TextEditingController appDownloadUrl;
  final TextEditingController customPrompt;
  final ConnectStrings strings;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _urlField(storefrontUrl, strings.storefrontUrl),
      _urlField(appDownloadUrl, strings.appDownloadUrl),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: customPrompt,
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(labelText: strings.customPrompt),
        ),
      ),
    ],
  );

  Widget _urlField(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.url,
      autocorrect: false,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty || isValidHttpsUrl(text)) return null;
        return strings.invalidHttpsUrl;
      },
    ),
  );
}
