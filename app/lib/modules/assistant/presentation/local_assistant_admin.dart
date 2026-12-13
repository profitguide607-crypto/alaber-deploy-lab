import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/assistant_settings.dart';
import '../infrastructure/local_assistant_service.dart';

class LocalAssistantAdminPanel extends ConsumerWidget {
  const LocalAssistantAdminPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(localAssistantServiceProvider)
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => const Text('تعذر قراءة إعدادات المساعد المحلي.'),
        data: (service) => service == null || !service.canManage
            ? const SizedBox.shrink()
            : _AdminBody(key: ObjectKey(service), service: service),
      );
}

class _AdminBody extends StatefulWidget {
  const _AdminBody({required this.service, super.key});
  final LocalAssistantService service;
  @override
  State<_AdminBody> createState() => _AdminBodyState();
}

class _AdminBodyState extends State<_AdminBody> {
  final question = TextEditingController(), answer = TextEditingController();
  late bool enabled, floating, products;
  late int memory;
  bool busy = false;
  String? message;
  bool get arabic => Localizations.localeOf(context).languageCode == 'ar';
  @override
  void initState() {
    super.initState();
    final p = widget.service.settings;
    enabled = p.enabled;
    floating = p.floating;
    products = p.products;
    memory = p.memoryMinutes;
  }

  @override
  void dispose() {
    question.dispose();
    answer.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy || !widget.service.canManage) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
      if (mounted) {
        setState(
          () => message = 'حُفظت البيانات المحلية بعد التحقق من النطاق.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              message = 'لم يُعتمد الحفظ؛ راجع السياق والصلاحيات وحدود الحقول.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            arabic ? 'إعدادات المساعد' : 'Assistant settings',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (message != null) Text(message!),
          SwitchListTile(
            title: const Text('تفعيل المساعد المحلي لهذه الشركة'),
            value: enabled,
            onChanged: busy ? null : (v) => setState(() => enabled = v),
          ),
          SwitchListTile(
            title: const Text('إظهار أيقونة المساعد العائمة'),
            value: floating,
            onChanged: busy ? null : (v) => setState(() => floating = v),
          ),
          SwitchListTile(
            title: const Text('السماح بوصف الكتالوج المنشور'),
            value: products,
            onChanged: busy ? null : (v) => setState(() => products = v),
          ),
          DropdownButtonFormField<int>(
            initialValue: memory,
            decoration: InputDecoration(
              labelText: arabic ? 'ذاكرة المحادثة المؤقتة' : 'Temporary chat memory',
            ),
            items: [
              DropdownMenuItem(
                value: 0,
                child: Text(arabic ? 'دون تاريخ — آخر جواب' : 'No history — last answer only'),
              ),
              DropdownMenuItem(value: 5, child: Text(arabic ? '5 دقائق' : '5 minutes')),
              DropdownMenuItem(value: 15, child: Text(arabic ? '15 دقيقة' : '15 minutes')),
            ],
            onChanged: busy ? null : (v) => setState(() => memory = v ?? 0),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => perform(
                    () => widget.service.configure(
                      AssistantSettings(
                        enabled: enabled,
                        floating: floating,
                        products: products,
                        memoryMinutes: memory,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.save_outlined),
            label: Text(arabic ? 'حفظ إعدادات المساعد' : 'Save assistant settings'),
          ),
          const Divider(height: 24),
          Text(arabic ? 'الأسئلة الشائعة' : 'Frequently asked questions'),
          TextField(
            controller: question,
            enabled: !busy,
            maxLength: 240,
            decoration: const InputDecoration(labelText: 'السؤال'),
          ),
          TextField(
            controller: answer,
            enabled: !busy,
            maxLength: 3000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'الإجابة'),
          ),
          OutlinedButton(
            onPressed: busy
                ? null
                : () => perform(
                    () => widget.service.saveDraft(question.text, answer.text),
                  ),
            child: const Text('حفظ كمسودة'),
          ),
          for (final row in widget.service.faqs())
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${row['question']}'),
                    Text('${row['answer']}'),
                    Text(
                      arabic
                      ? 'الإصدار ${row['revision']} · ${row['approved'] == true ? 'معتمد' : 'مسودة'}'
                      : 'Revision ${row['revision']} · ${row['approved'] == true ? 'Approved' : 'Draft'}',
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => perform(
                              () => widget.service.review(
                                '${row['id']}',
                                approve: row['approved'] != true,
                              ),
                            ),
                      child: Text(
                        row['approved'] == true
                            ? (arabic ? 'إلغاء الاعتماد' : 'Revoke approval')
                            : (arabic ? 'اعتماد الإجابة' : 'Approve answer'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Text(
            arabic
                ? 'حد الشركة: 100 سؤال و5 مصادر لكل إجابة. مسح المحادثة يزيل الذاكرة المؤقتة فقط.'
                : 'Limit: 100 questions per company and up to 5 sources per answer. Clearing chat only clears temporary memory.',
          ),
        ],
      ),
    ),
  );
}
