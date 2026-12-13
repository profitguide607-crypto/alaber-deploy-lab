import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../modules/assistant/presentation/local_assistant_admin.dart';

class ConnectAssistantChatSections extends StatelessWidget {
  const ConnectAssistantChatSections({super.key});

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: const Icon(Icons.auto_awesome),
            title: Text(arabic ? 'المساعد الذكي' : 'Smart assistant'),
            subtitle: Text(
              arabic
                  ? 'الشخصيات، المعرفة، والإجابات المعتمدة'
                  : 'Personas, knowledge and reviewed answers',
            ),
            children: const [
              Padding(
                padding: EdgeInsets.all(8),
                child: LocalAssistantAdminPanel(),
              ),
            ],
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: Text(arabic ? 'الدردشة ومراسلات العملاء' : 'Customer chat'),
            subtitle: Text(
              arabic
                  ? 'افتح صندوق الرسائل لإدارة المحادثات'
                  : 'Open the inbox to manage conversations',
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/messages'),
          ),
        ),
      ],
    );
  }
}
