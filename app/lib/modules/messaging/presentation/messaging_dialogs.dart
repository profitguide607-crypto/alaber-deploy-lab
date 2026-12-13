import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../../core/widgets/international_phone_field.dart';

import 'package:flutter/material.dart';

import '../domain/messaging_models.dart';
import 'chat_style.dart';

Future<String?> createConversation(
  BuildContext context,
  MessagingPort repo, {
  bool support = false,
}) async {
  final people = (support ? await repo.agents() : await repo.candidates())
      .where((p) => p.id != repo.user)
      .toList();
  if (!context.mounted || !repo.valid) return null;
  if (people.isEmpty) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('لا توجد جهة متاحة بعد'),
        content: Text(
          support
              ? 'لم تُنشر جهة خدمة عملاء لهذه الشركة بعد. يمكن للمسؤول إضافتها من إدارة خدمة العملاء.'
              : 'لا يوجد مستخدم مؤهل للمراسلة في هذه الشركة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
    return null;
  }
  final title = TextEditingController(text: support ? 'خدمة العملاء' : '');
  final selected = <String>{};
  bool group = false, busy = false;
  String? error;
  try {
    return await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(support ? 'مراسلة خدمة العملاء' : 'محادثة جديدة'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!support)
                    TextField(
                      controller: title,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'اسم المحادثة أو المجموعة',
                      ),
                    ),
                  if (repo.canManage && !support)
                    SwitchListTile(
                      title: const Text('مجموعة خاصة'),
                      subtitle: const Text(
                        'لن يرى المدعو الرسائل حتى يوافق على الانضمام.',
                      ),
                      value: group,
                      onChanged: busy
                          ? null
                          : (v) => update(() {
                              group = v;
                              selected.clear();
                            }),
                    ),
                  for (final p in people)
                    CheckboxListTile(
                      value: selected.contains(p.id),
                      title: Text(p.name),
                      subtitle: p.phone.isEmpty
                          ? null
                          : Text(p.phone, textDirection: TextDirection.ltr),
                      onChanged: busy
                          ? null
                          : (v) => update(() {
                              if (!group) selected.clear();
                              if (v == true) {
                                selected.add(p.id);
                              } else {
                                selected.remove(p.id);
                              }
                            }),
                    ),
                  Text(
                    support
                        ? 'اختر جهة واحدة. لن تُشارك محادثتك مع المساعد أو أي كشف حساب تلقائيًا.'
                        : 'المشاركة بدعوة واضحة. لا تشمل الدعوة رسائل ما قبل الانضمام.',
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: busy || selected.isEmpty
                  ? null
                  : () async {
                      update(() => busy = true);
                      try {
                        final name = support
                            ? 'خدمة العملاء'
                            : title.text.trim().isEmpty
                            ? people
                                  .firstWhere((p) => p.id == selected.first)
                                  .name
                            : title.text;
                        final id = await repo.create(
                          name,
                          support
                              ? 'support'
                              : group
                              ? 'group'
                              : 'direct',
                          selected.toList(),
                        );
                        if (ctx.mounted && repo.valid) Navigator.pop(ctx, id);
                      } catch (_) {
                        if (ctx.mounted) {
                          update(() => error = friendlyChatError());
                        }
                      } finally {
                        if (ctx.mounted) update(() => busy = false);
                      }
                    },
              child: Text(busy ? 'جارٍ التجهيز…' : 'فتح المحادثة'),
            ),
          ],
        ),
      ),
    );
  } finally {
    title.dispose();
  }
}

Future<void> manageService(BuildContext context, MessagingPort repo) async {
  if (!repo.canManage) return;
  final people = await repo.candidates();
  final agents = await repo.agents();
  if (!context.mounted || !repo.valid) return;
  final name = TextEditingController(), phone = TextEditingController();
  IsoCode country = IsoCode.YE;
  String? selected;
  bool active = true, busy = false;
  String? error;
  try {
    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('إدارة خدمة العملاء'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'اختر مستخدمًا مسجلًا في الشركة لنشره جهة تواصل. الرقم اختياري للعرض فقط؛ لا ينشئ حسابًا ولا يفتح واتساب.',
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'المندوب'),
                    items: [
                      for (final p in people)
                        DropdownMenuItem(value: p.id, child: Text(p.name)),
                    ],
                    onChanged: busy
                        ? null
                        : (id) => update(() {
                            selected = id;
                            name.text = people
                                .firstWhere((p) => p.id == id)
                                .name;
                            final found = agents.where((p) => p.id == id);
                            phone.text = found.isEmpty ? '' : found.first.phone;
                          }),
                  ),
                  TextField(
                    controller: name,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'الاسم الظاهر للعملاء',
                    ),
                  ),
                  InternationalPhoneField(
                    controller: phone,
                    country: country,
                    onCountry: (v) => update(() => country = v),
                    enabled: !busy,
                    label: 'رقم خدمة العملاء — اختياري',
                    mobile: false,
                    optional: true,
                  ),
                  SwitchListTile(
                    title: const Text('إتاحة جهة التواصل'),
                    value: active,
                    onChanged: busy ? null : (v) => update(() => active = v),
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: busy || selected == null
                  ? null
                  : () async {
                      String number;
                      try {
                        number = phone.text.trim().isEmpty
                            ? ''
                            : internationalPhone(
                                phone.text,
                                country,
                                mobile: false,
                              );
                      } catch (_) {
                        update(() => error = 'تحقق من البلد ورقم الهاتف');
                        return;
                      }
                      update(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await repo.enroll(selected!, name.text, number, active);
                        if (ctx.mounted && repo.valid) Navigator.pop(ctx);
                      } catch (_) {
                        if (ctx.mounted) {
                          update(() => error = friendlyChatError());
                        }
                      } finally {
                        if (ctx.mounted) update(() => busy = false);
                      }
                    },
              child: const Text('حفظ جهة التواصل'),
            ),
          ],
        ),
      ),
    );
  } finally {
    name.dispose();
    phone.dispose();
  }
}
