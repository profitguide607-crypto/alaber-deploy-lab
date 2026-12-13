import 'package:flutter/material.dart';

import 'connect_strings.dart';

class ConnectConnectionBanner extends StatelessWidget {
  const ConnectConnectionBanner({
    required this.connected,
    required this.active,
    super.key,
  });

  final bool connected;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final strings = ConnectStrings.of(context);
    final ready = connected && active;
    return Card(
      color: (ready ? Colors.green : Colors.orange).withValues(alpha: .12),
      child: ListTile(
        leading: Icon(
          ready ? Icons.check_circle_outline : Icons.info_outline,
          color: ready ? Colors.green : Colors.orange,
        ),
        title: Text(ready ? strings.connected : strings.disconnected),
        subtitle: Text(
          ready ? strings.assistantEnabled : strings.oauthUnavailable,
        ),
      ),
    );
  }
}
