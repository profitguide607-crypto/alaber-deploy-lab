import 'package:flutter/material.dart';

import 'connect_connection_banner.dart';

class ConnectWhatsAppSection extends StatelessWidget {
  const ConnectWhatsAppSection({
    required this.connected,
    required this.active,
    required this.loading,
    required this.hasError,
    required this.retryLabel,
    required this.onRetry,
    required this.child,
    this.offlineMessage,
    super.key,
  });

  final bool connected, active, loading, hasError;
  final String retryLabel;
  final VoidCallback onRetry;
  final Widget child;
  final String? offlineMessage;

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Card(
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      initiallyExpanded: true,
      leading: const Icon(Icons.link),
      title: Text(arabic ? 'WhatsApp وMeta' : 'WhatsApp and Meta'),
      subtitle: Text(arabic ? 'الربط والرقم والإعدادات' : 'Connection, phone and settings'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConnectConnectionBanner(connected: connected, active: active),
              if (offlineMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(offlineMessage!),
                ),
              if (loading) const LinearProgressIndicator(),
              if (hasError)
                TextButton(onPressed: onRetry, child: Text(retryLabel)),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ],
    ),
  );
  }
}

class ConnectWhatsAppStepForm extends StatelessWidget {
  const ConnectWhatsAppStepForm({
    required this.formKey,
    required this.currentStep,
    required this.busy,
    required this.nextLabel,
    required this.saveLabel,
    required this.backLabel,
    required this.onStepTapped,
    required this.onContinue,
    required this.onCancel,
    required this.steps,
    super.key,
  });

  final GlobalKey<FormState> formKey;
  final int currentStep;
  final bool busy;
  final String nextLabel, saveLabel, backLabel;
  final ValueChanged<int> onStepTapped;
  final VoidCallback onContinue, onCancel;
  final List<Step> steps;

  @override
  Widget build(BuildContext context) => Form(
    key: formKey,
    child: Stepper(
      currentStep: currentStep,
      onStepTapped: onStepTapped,
      onStepContinue: onContinue,
      onStepCancel: onCancel,
      controlsBuilder: (context, details) => Row(
        children: [
          FilledButton(
            onPressed: busy ? null : details.onStepContinue,
            child: Text(currentStep == steps.length - 1 ? saveLabel : nextLabel),
          ),
          if (currentStep > 0)
            TextButton(
              onPressed: busy ? null : details.onStepCancel,
              child: Text(backLabel),
            ),
        ],
      ),
      steps: steps,
    ),
  );
}
