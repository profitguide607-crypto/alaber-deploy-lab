import 'package:flutter/material.dart';

import 'guest_link_status_label.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../cart/guest_authority_bridge.dart';
import '../../core/sync/sync_providers.dart';

/// Explicit transport preparation/review in the existing account screen.
/// No automatic account conversion, cart transfer or background connection.
class GuestAuthorityCard extends ConsumerStatefulWidget {
  const GuestAuthorityCard({super.key});
  @override
  ConsumerState<GuestAuthorityCard> createState() => _GuestAuthorityCardState();
}

class _GuestAuthorityCardState extends ConsumerState<GuestAuthorityCard> {
  bool _busy = false;
  String? _message, _messageScope;
  GuestLinkReview? _review;
  String? _reviewScope;

  String _scope() => [
    identityHashCode(ref.read(sessionProvider).asData?.value),
    identityHashCode(ref.read(localDatabaseProvider).asData?.value),
    identityHashCode(ref.read(networkSettingsProvider)),
    ref.read(selectedCompanyProvider),
    ref.read(selectedWarehouseProvider),
  ].join('|');

  @override
  Widget build(BuildContext context) {
    ref.watch(syncDataRevisionProvider);
    final actor = ref.watch(sessionProvider).asData?.value;
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final settings = ref.watch(networkSettingsProvider);
    final company = ref.watch(selectedCompanyProvider);
    final warehouse = ref.watch(selectedWarehouseProvider);
    if (actor == null ||
        !actor.isActive ||
        actor.mustChangePassword ||
        (!actor.isGuest && actor.isLocalOnly)) {
      return const SizedBox.shrink();
    }
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final scope = _scope();
    final companyRow = db == null || db.isClosed || company == null
        ? null
        : LocalEntityStore(db).get('company', company);
    final allowed =
        db != null &&
        !db.isClosed &&
        !db.isMaintenanceActive &&
        !db.requiresRestoreReview &&
        !localOfflineReview &&
        settings.allowsNetwork &&
        company != null &&
        warehouse != null &&
        companyRow != null &&
        companyRow['local_only'] != true;
    final progress = ref.read(guestAuthorityBridgeProvider).linkProgress();
    final linked = progress?['server_linked'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ar
                  ? 'ربط زيارتك بالحساب'
                  : 'Link your store visit to this account',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              ar
                  ? 'راجع سلة زيارتك وطلباتها لدى المتجر قبل تأكيد الربط. بيانات هذا الجهاز لا تنتقل بهذه الخطوة، ولا يُفعّل حساب جديد أو يُؤكد رقم الهاتف.'
                  : 'Review your store visit before confirming the link. This step does not transfer this device’s cart or orders, activate an account or verify a phone number.',
            ),
            if (!allowed)
              Text(
                ar
                    ? 'اتصل بالمتجر واختر الشركة الصحيحة للمتابعة. لن تُنقل بيانات هذا الجهاز.'
                    : 'Connect to the store and select the matching company. This device’s data will not be transferred.',
              ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              Text(
                linked
                    ? (ar
                          ? 'تم تأكيد ربط الزيارة فقط. لم يُفعّل حساب أو تُؤكد دفعة أو تُنقل بيانات هذا الجهاز.'
                          : 'Visit link confirmed only. No account activation, payment confirmation or device data transfer.')
                    : (ar
                          ? 'حالة طلبك: ${guestLinkStatusLabel(progress['status'], arabic: true)}. لم يتأكد الربط بعد.'
                          : 'Request status: ${guestLinkStatusLabel(progress['status'], arabic: false)}. Linking is not confirmed yet.'),
                key: const Key('guest-link-progress'),
              ),
            ],
            if (_messageScope == scope && _message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, key: const Key('guest-authority-status')),
            ],
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const Key('guest-authority-action'),
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link_outlined),
              onPressed: !allowed || _busy || progress != null
                  ? null
                  : () => _run(actor.isGuest, ar),
              label: Text(
                actor.isGuest
                    ? (ar
                          ? 'متابعة زيارتك لدى المتجر'
                          : 'Continue your store visit')
                    : (ar
                          ? 'فحص ربط الزيارة بهذا الحساب'
                          : 'Review guest link to this account'),
              ),
            ),
            if (!actor.isGuest &&
                progress == null &&
                _review != null &&
                _reviewScope == scope)
              TextButton(
                key: const Key('guest-link-queue'),
                onPressed: allowed && !_busy ? () => _queue(ar) : null,
                child: Text(
                  ar ? 'مراجعة تأكيد الربط' : 'Review server link confirmation',
                ),
              ),
            if (progress != null && !linked)
              TextButton(
                key: const Key('guest-link-resume'),
                onPressed: allowed && settings.syncEnabled && !_busy
                    ? () => _send('${progress['operation_id']}', ar)
                    : null,
                child: Text(
                  ar
                      ? 'متابعة العملية نفسها وفق سياسة المزامنة'
                      : 'Resume the same operation under sync policy',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(bool guest, bool ar) async {
    final scope = _scope();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(ar ? 'تأكيد المراجعة' : 'Confirm review'),
        content: Text(
          ar
              ? (guest
                    ? 'سيتم الاتصال بالمتجر لمتابعة زيارتك على هذا الجهاز. لن تُرسل سلة هذا الجهاز أو طلباته ولن يُفعّل حساب جديد.'
                    : 'سيتم التحقق من حسابك وزيارتك لدى المتجر للعرض فقط. لن يتم الربط دون تأكيد منك.')
              : (guest
                    ? 'Connect to the store to continue your visit securely. This device’s cart and orders will not be sent and no account will be activated.'
                    : 'Check your account and store visit for review only. Linking requires your separate confirmation.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('guest-authority-confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(ar ? 'متابعة' : 'Continue'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted || _scope() != scope) return;
    setState(() {
      _busy = true;
      _message = null;
      _review = null;
      _reviewScope = null;
    });
    String message;
    try {
      final bridge = ref.read(guestAuthorityBridgeProvider);
      if (guest) {
        await bridge.prepare();
        message = ar
            ? 'تم التحقق من زيارتك لدى المتجر؛ لم يُنشأ حساب ولم تُنقل بيانات أعمال.'
            : 'Store visit verified. No account was created or data transferred.';
      } else {
        final result = await bridge.preview();
        if (mounted && _scope() == scope) {
          _review = bridge.reviewedLink;
          _reviewScope = scope;
        }
        message = ar
            ? 'ملخص الزيارة: ${result['guest_item_count']} سطور سلة و${result['guest_order_count']} طلبات. لم يُنفذ الربط أو التفعيل.'
            : 'Visit summary: ${result['guest_item_count']} cart lines, ${result['guest_order_count']} orders. Linking and activation were not performed.';
      }
    } catch (_) {
      // Never expose Dio request/header details (guest bearer, account tokens).
      message = ar
          ? 'لم تكتمل المراجعة. تحقق من الاتصال وحسابك والشركة المختارة. لم تُنقل بياناتك أو تُحذف زيارتك السابقة.'
          : 'Review incomplete. Check your connection, account and selected company. Your data and previous visit are unchanged.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_scope() == scope) {
        _messageScope = scope;
        _message = message;
      }
    });
  }

  Future<void> _queue(bool ar) async {
    final review = _review;
    final scope = _scope();
    if (review == null || _reviewScope != scope) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(ar ? 'تأكيد ربط زيارتك' : 'Confirm visit link'),
        content: Text(
          ar
              ? 'راجعت ${review.cartLines} عناصر سلة و${review.orderCount} طلبات لدى المتجر. سيُحفظ طلب الربط على الجهاز ويُرسل عند السماح بالاتصال. بعد تأكيده تتابع هذه الزيارة من حسابك بدل دخول الزائر. لن تُنقل بيانات هذا الجهاز أو يُفعّل حساب أو تُؤكد دفعة بهذه الخطوة.'
              : 'Reviewed ${review.cartLines} cart items and ${review.orderCount} store orders. Your request will be saved on this device and sent when connection is allowed. Once confirmed, continue this visit through your account instead of guest access. No device data transfer, payment confirmation or account activation occurs.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('guest-link-consent'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              ar ? 'أوافق على ربط هذه الزيارة' : 'Confirm this visit link',
            ),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted || _scope() != scope) return;
    setState(() => _busy = true);
    String message;
    try {
      await ref.read(guestAuthorityBridgeProvider).confirmLink(review);
      message = ar
          ? 'حُفظ طلب الربط على هذا الجهاز. انتظر تأكيد المتجر لمعرفة النتيجة.'
          : 'Your request is saved on this device. Wait for the store to confirm the result.';
    } catch (_) {
      message = ar
          ? 'تعذر اعتماد طلب جديد. راجع النطاق والعملية المحفوظة؛ لا تُنشئ طلبًا بديلًا لنتيجة غير مؤكدة.'
          : 'Request not confirmed. Review the original scope/operation; never replace an uncertain result with a new request.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_scope() == scope) {
        _messageScope = scope;
        _message = message;
        _review = null;
      }
    });
  }

  Future<void> _send(String operation, bool ar) async {
    final scope = _scope();
    setState(() => _busy = true);
    try {
      await ref.read(syncRuntimeProvider).runOperation(operation);
    } catch (_) {
      // Retain the original operation and proof; never expose bearer details.
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_scope() == scope) {
        _messageScope = scope;
        _message = ar
            ? 'راجع حالة الطلب أعلاه. إذا احتاج مراجعة فلا تُنشئ طلبًا جديدًا بديلًا.'
            : 'Check the request status above. If review is needed, do not create a replacement request.';
      }
    });
  }
}
