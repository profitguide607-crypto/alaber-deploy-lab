import 'dart:convert';

import 'chat_group_controls.dart';
import 'store_knowledge_editor.dart';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:geolocator/geolocator.dart';
import 'package:printing/printing.dart';

import '../application/chat_engine_controller.dart';
import '../domain/chat_engine_contract.dart';
import '../infrastructure/device_downloads.dart';
import '../infrastructure/chat_local_notifications.dart';
import '../infrastructure/chat_media_upload.dart';
import 'package:app/core/widgets/status_snack.dart';

class ChatLocalActions extends StatelessWidget {
  const ChatLocalActions({required this.engine, super.key});
  final ChatEngineController engine;
  Future<void> run(BuildContext context, String action) async {
    try {
      final transport = engine.transport;
      if (action == 'group') {
        await manageChatGroup(context, engine);
        return;
      }
      if (action == 'knowledge') {
        await editStoreKnowledge(context, transport);
        return;
      }
      if (action == 'memory') {
        final data = Map<String, dynamic>.from(
          await transport.engine('${engine.path}/memory') as Map,
        );
        if (context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('طلبات العميل — قراءة فقط'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final order in (data['last_orders'] as List? ?? []))
                      ListTile(
                        title: Text('طلب ${order['order_number']}'),
                        subtitle: Text(
                          'الحالة: ${order['status']} — العملة: ${order['currency']}',
                        ),
                      ),
                    Text('${data['note'] ?? ''}'),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
          );
        }
        return;
      }
      if (action == 'permission') {
        await ChatLocalNotifications.requestPermission();
        return;
      }
      if (action == 'clear') {
        final count = await ChatDeviceDownloads.clear();
        if (context.mounted) {
          showAutoSnack(context, 'حُذفت $count نسخة من الجهاز فقط. سجل السيرفر محفوظ.',);
        }
        return;
      }
      if (action == 'location') {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return;
        }
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            timeLimit: Duration(seconds: 20),
          ),
        );
        if (!context.mounted || !engine.live) return;
        final confirm = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('مشاركة الموقع'),
            content: Text('${p.latitude}, ${p.longitude}'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('مشاركة'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          engine.input.text = 'موقع تمت مشاركته باختيار المستخدم';
          await engine.send(
            type: 'location',
            payload: {'latitude': p.latitude, 'longitude': p.longitude},
          );
        }
        return;
      }
      if (action == 'pdf' && transport is ChatBinaryTransport) {
        final bytes = await (transport as ChatBinaryTransport).engineBytes(
          '${engine.path}/export.pdf',
        );
        if (context.mounted) {
          await Printing.sharePdf(bytes: bytes, filename: 'AlABER-chat.pdf');
        }
        return;
      }
      if (action == 'monitor') {
        final data = Map<String, dynamic>.from(
          await transport.engine('monitor') as Map,
        );
        if (context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('مراقبة الدردشة — اليوم UTC'),
              content: Text(
                'رسائل اليوم: ${data['messages_today']}\nمحادثات نشطة: ${data['active_conversations']}\nنسبة الرد: ${data['response_ratio'] == null ? 'لا بيانات' : '${((data['response_ratio'] as num) * 100).toStringAsFixed(1)}%'}',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
          );
        }
        return;
      }
      if (action == 'business') {
        final value = Map<String, dynamic>.from(
          await transport.engine('business') as Map,
        );
        if (!context.mounted) return;
        final greet = TextEditingController(text: '${value['greeting'] ?? ''}'),
            away = TextEditingController(text: '${value['away'] ?? ''}');
        try {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('ترحيب وخارج الدوام'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: greet,
                    decoration: const InputDecoration(
                      labelText: 'رسالة الترحيب',
                    ),
                  ),
                  TextField(
                    controller: away,
                    decoration: const InputDecoration(labelText: 'خارج الدوام'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('حفظ'),
                ),
              ],
            ),
          );
          if (ok == true) {
            await transport.engine(
              'business',
              method: 'PUT',
              data: {
                ...value,
                'greeting': greet.text,
                'away': away.text,
                'quick_replies': value['quick_replies_json'] is String
                    ? jsonDecode(value['quick_replies_json'] as String)
                    : value['quick_replies'] ?? {},
              },
            );
          }
        } finally {
          greet.dispose();
          away.dispose();
        }
        return;
      }
      if (action == 'transfer' || action == 'group') {
        final people = await engine.repo.candidates();
        if (!context.mounted) return;
        final target = await showDialog<String>(
          context: context,
          builder: (c) => SimpleDialog(
            title: Text(
              action == 'transfer'
                  ? 'تحويل مع منح الاطلاع على السجل'
                  : 'دعوة للمجموعة',
            ),
            children: [
              for (final p in people)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(c, p.id),
                  child: Text(p.name),
                ),
            ],
          ),
        );
        if (target != null) {
          await transport.engine(
            '${engine.path}/${action == 'transfer' ? 'transfer' : 'group'}',
            method: 'POST',
            data: action == 'transfer'
                ? {'target': target}
                : {'user': target, 'action': 'invite'},
          );
        }
        return;
      }
    } catch (_) {
      if (context.mounted) {
        showAutoSnack(context, 'هذه العملية تحتاج خادم AlABER المحلي وصلاحياته أو صلاحية الجهاز. لم يُحذف شيء من السيرفر.',);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'أدوات الدردشة المحلية',
    onSelected: (a) => run(context, a),
    itemBuilder: (_) => [
      const PopupMenuItem(
        value: 'location',
        child: Text('مشاركة موقعي باختيار صريح'),
      ),
      if (!engine.repo.local)
        const PopupMenuItem(value: 'pdf', child: Text('تصدير PDF للسجل')),
      const PopupMenuItem(
        value: 'permission',
        child: Text('تفعيل إشعارات الدردشة المحلية'),
      ),
      const PopupMenuItem(
        value: 'clear',
        child: Text('مسح نسخ الوسائط من الجهاز فقط'),
      ),
      if (engine.repo.canManage) ...[
        const PopupMenuItem(
          value: 'knowledge',
          child: Text('معرفة المتجر والأسئلة العامة'),
        ),
        if (!engine.repo.local && engine.room.kind != 'group')
          const PopupMenuItem(
            value: 'memory',
            child: Text('طلبات العميل — قراءة فقط'),
          ),
        if (!engine.repo.local)
          const PopupMenuItem(value: 'monitor', child: Text('مراقبة الدردشة')),
        if (!engine.repo.local)
          const PopupMenuItem(
            value: 'business',
            child: Text('الترحيب وخارج الدوام'),
          ),
        if (!engine.repo.local)
          const PopupMenuItem(
            value: 'transfer',
            child: Text('تحويل للمدير مع السجل'),
          ),
        if (engine.room.kind == 'group')
          const PopupMenuItem(
            value: 'group',
            child: Text('إدارة أعضاء المجموعة'),
          ),
      ],
    ],
  );
}

Future<void> uploadChatVoice(
  BuildContext context,
  ChatEngineController engine,
  XFile file,
  List<double> waveform,
) async {
  try {
    final meta = await ChatMediaUpload.uploadFile(
      engine.transport,
      engine.room.id,
      () => context.mounted && engine.live,
      file,
      voice: true,
    );
    if (meta == null || !context.mounted) return;
    engine.input.text = 'رسالة صوتية';
    await engine.send(
      type: 'voice',
      mediaId: meta['media_id'],
      payload: {'waveform': waveform, 'mime': meta['mime']},
    );
  } catch (_) {
    if (context.mounted) {
      showAutoSnack(context, 'تعذر رفع التسجيل إلى السيرفر المحلي.');
    }
  }
}
