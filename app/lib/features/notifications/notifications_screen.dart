import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'notifications_repository.dart';
import '../../core/printing/snapshot_document_action.dart';
import 'package:app/core/widgets/status_snack.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  String? _status;
  String? _companyId;
  bool _loading = false;
  List<AppNotification> _items = [];
  String? _error;
  int _refreshGeneration = 0;
  Object? _displayActor;
  bool _canView(AppNotification notification) {
    final actor = ref.read(sessionProvider).asData?.value;
    final company = _companyId ?? ref.read(selectedCompanyProvider);
    return actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        notification.companyId == company &&
        notification.recipientUserId == actor.id &&
        (actor.isWorkspaceOwner ||
            actor.companyRoles.containsKey(notification.companyId));
  }

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final id = _companyId ?? ref.read(selectedCompanyProvider);
    final actor = ref.read(sessionProvider).asData?.value;
    final generation = ++_refreshGeneration;
    if (id == null || actor == null || !mounted) return;
    bool current() =>
        mounted &&
        generation == _refreshGeneration &&
        identical(ref.read(sessionProvider).asData?.value, actor) &&
        (_companyId ?? ref.read(selectedCompanyProvider)) == id;
    setState(() {
      _displayActor = actor;
      _loading = true;
      _error = null;
      _items = [];
      _companyId = id;
    });
    try {
      final rows = await ref
          .read(notificationsRepositoryProvider)
          .list(id, status: _status);
      if (current()) {
        setState(() {
          _items = rows.where(_canView).toList();
          _loading = false;
        });
      }
    } catch (e) {
      if (current()) {
        setState(() {
          _error = _ar
              ? 'تعذر تحميل الإشعارات. تحقق من الصلاحيات والاتصال.'
              : 'Unable to load notifications. Check access and connection.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _action(AppNotification n, {required bool resolve}) async {
    if (!_canView(n)) return;
    final actor = ref.read(sessionProvider).asData?.value;
    try {
      final repo = ref.read(notificationsRepositoryProvider);
      if (n.status == 'unread') await repo.markRead(n.companyId, n.id);
      if (!mounted ||
          !_canView(n) ||
          !identical(ref.read(sessionProvider).asData?.value, actor)) {
        return;
      }
      if (resolve) await repo.resolve(n.companyId, n.id);
      await _refresh();
    } catch (e) {
      if (mounted) {
        showAutoSnack(context, _ar
                  ? 'تعذر تحديث الإشعار. أعد المحاولة.'
                  : 'Unable to update this notice. Please retry.',);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(sessionProvider).asData?.value;
    final companies = ref.watch(companiesProvider);
    final selected = _companyId ?? ref.watch(selectedCompanyProvider);
    final visibleItems = _items.where(_canView).toList();
    final sameActor = identical(_displayActor, actor);
    final displayLoading = sameActor && _loading;
    final displayError = sameActor ? _error : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(_ar ? 'صندوق الإشعارات' : 'Notifications'),
        actions: [
          const HeaderTools(),
          if (selected != null &&
              actor?.isActive == true &&
              actor?.isGuest == false &&
              (actor?.isWorkspaceOwner == true ||
                  actor!.companyRoles.containsKey(selected)))
            FutureBuilder<int>(
              key: ValueKey((actor, selected)),
              future: ref
                  .read(notificationsRepositoryProvider)
                  .unreadCount(selected),
              builder: (_, s) => Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Badge(
                  label: Text('${s.data ?? 0}'),
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            companies.when(
              data: (rows) => DropdownButtonFormField<String>(
                initialValue: rows.any((c) => c.id == selected)
                    ? selected
                    : null,
                decoration: InputDecoration(
                  labelText: _ar ? 'الشركة' : 'Company',
                  border: const OutlineInputBorder(),
                ),
                items: rows
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(_ar ? c.nameAr : c.nameEn),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _companyId = v);
                    _refresh();
                  }
                },
              ),
              error: (e, _) => Text(e.toString()),
              loading: () => const LinearProgressIndicator(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                _filter(null, 'الكل', 'All'),
                _filter('unread', 'غير مقروء', 'Unread'),
                _filter('read', 'مقروء', 'Read'),
                _filter('resolved', 'محلول', 'Resolved'),
              ],
            ),
            const SizedBox(height: 12),
            if (displayLoading) const LinearProgressIndicator(),
            if (displayError != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  displayError,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (!displayLoading && displayError == null && visibleItems.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(_ar ? 'لا توجد إشعارات' : 'No notifications'),
                ),
              ),
            ...visibleItems.map(_tile),
          ],
        ),
      ),
    );
  }

  Widget _filter(String? value, String ar, String en) => ChoiceChip(
    label: Text(_ar ? ar : en),
    selected: _status == value,
    onSelected: (_) {
      setState(() => _status = value);
      _refresh();
    },
  );

  Widget _tile(AppNotification n) {
    final unread = n.status == 'unread';
    return Card(
      color: unread ? Theme.of(context).colorScheme.primaryContainer : null,
      child: ListTile(
        isThreeLine: true,
        leading: Icon(
          unread ? Icons.notifications_active : Icons.notifications_none,
        ),
        title: Text(
          n.title(_ar),
          style: TextStyle(fontWeight: unread ? FontWeight.bold : null),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${n.body(_ar)}\n${n.createdAt}'),
            SnapshotDocumentAction(
              companyId: n.companyId,
              documentId: n.id,
              scopeKey: n.recipientUserId ?? '',
              label: _ar ? 'معاينة الإشعار' : 'Preview notice',
              canRead: (_) => _canView(n),
              snapshot: (r) {
                final companies = r.read(companiesProvider).asData?.value;
                final company = companies
                    ?.where((c) => c.id == n.companyId)
                    .firstOrNull;
                if (company == null || !_canView(n)) {
                  throw StateError('notice_scope_changed');
                }
                return DocumentSnapshot(
                  title: n.title(_ar),
                  companyName: company.nameFor(_ar),
                  identity: n.id,
                  fields: [
                    (_ar ? 'التاريخ' : 'Date', n.createdAt),
                    (_ar ? 'الرسالة' : 'Message', n.body(_ar)),
                  ],
                  notice: _ar
                      ? 'نسخة من إشعار المستخدم الحالي؛ ليست فاتورة أو إشعارًا ضريبيًا أو إثبات دفع.'
                      : 'Copy of this user notice; not an invoice, tax note or payment proof.',
                );
              },
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) => _action(n, resolve: v == 'resolve'),
          itemBuilder: (_) => [
            if (unread)
              PopupMenuItem(
                value: 'read',
                child: Text(_ar ? 'تحديد كمقروء' : 'Mark as read'),
              ),
            if (n.status != 'resolved')
              PopupMenuItem(
                value: 'resolve',
                child: Text(_ar ? 'حل الإشعار' : 'Resolve'),
              ),
          ],
        ),
        onTap: () {
          if (!_canView(n)) return;
          if (n.actionPath != null && n.actionPath!.startsWith('/')) {
            context.push(n.actionPath!);
          }
          if (unread) _action(n, resolve: false);
        },
      ),
    );
  }
}
