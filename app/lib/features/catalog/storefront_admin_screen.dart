import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/image_reference_field.dart';
import 'catalog_repository.dart';
import 'storefront_repository.dart';
import 'storefront_settings.dart';
import 'storefront_card_editor.dart';
import 'storefront_cards.dart';
import 'package:app/core/widgets/status_snack.dart';

class StorefrontAdminScreen extends ConsumerStatefulWidget {
  const StorefrontAdminScreen({super.key});
  @override
  ConsumerState<StorefrontAdminScreen> createState() =>
      _StorefrontAdminScreenState();
}

class _StorefrontAdminScreenState extends ConsumerState<StorefrontAdminScreen> {
  final title = TextEditingController(),
      subtitle = TextEditingController(),
      announcement = TextEditingController(),
      primary = TextEditingController(),
      accent = TextEditingController();
  final form = GlobalKey<FormState>();
  final images = <TextEditingController>[];
  List<StorefrontCard> cards = [];
  StorefrontDocument? document;
  bool motion = true, busy = false, stale = false, uncertain = false;
  String? error;
  Object? actor, database, network;
  @override
  void dispose() {
    for (final c in [
      title,
      subtitle,
      announcement,
      primary,
      accent,
      ...images,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool current() =>
      mounted &&
      !stale &&
      document != null &&
      ref.read(selectedCompanyProvider) == document!.company &&
      identical(actor, ref.read(sessionProvider).asData?.value) &&
      identical(database, ref.read(localDatabaseProvider).asData?.value) &&
      identical(network, ref.read(networkSettingsProvider));
  void load(StorefrontDocument value) {
    document = value;
    final s = value.settings;
    title.text = s.title;
    subtitle.text = s.subtitle;
    announcement.text = s.announcement;
    primary.text = s.primary;
    accent.text = s.accent;
    cards = List.of(s.cards);
    motion = s.motion;
    for (final c in images) {
      c.dispose();
    }
    images.clear();
    images.addAll(s.loginImages.map((s) => TextEditingController(text: s)));
    actor = ref.read(sessionProvider).asData?.value;
    database = ref.read(localDatabaseProvider).asData?.value;
    network = ref.read(networkSettingsProvider);
  }

  StorefrontSettings draft(bool local) => StorefrontSettings.parse({
    'title': title.text,
    'subtitle': subtitle.text,
    'announcement': announcement.text,
    'primary': primary.text,
    'accent': accent.text,
    'motion': motion,
    'cards': cards.map((c) => c.toJson()).toList(),
    'loginImages': images.map((c) => c.text).toList(),
  }, local: local);
  Future<void> save(bool local) async {
    if (busy ||
        uncertain ||
        !current() ||
        form.currentState?.validate() != true) {
      return;
    }
    final company = document!.company, revision = document!.revision;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final settings = draft(local);
      final saved = await ref
          .read(storefrontRepositoryProvider)
          .save(company, revision, settings.toJson());
      if (!mounted || !current()) return;
      setState(() => document = saved);
      ref.invalidate(storefrontProvider(company));
      showAutoSnack(context, local
                ? 'حُفظت هوية المتجر في مساحة الشركة المحلية.'
                : 'حُفظت هوية الشركة وتم التحقق من استجابة السيرفر.',);
    } catch (e) {
      if (current()) {
        setState(() {
          uncertain = e.toString().contains('storefront_ack_uncertain');
          error = uncertain
              ? 'نتيجة الحفظ غير مؤكدة؛ لا تعِد الإرسال. أعد القراءة لمراجعة النسخة المحفوظة.'
              : 'لم يُعتمد الحفظ؛ راجع الصلاحية والنصوص والصور والتصنيفات أو أعد القراءة عند تعارض النسخ.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(
    bool local,
    List<CatalogCategory> categories, {
    int? index,
  }) async {
    if (busy || !current()) return;
    final result = await showDialog<StorefrontCard>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StorefrontCardEditor(
        card: index == null ? null : cards[index],
        categories: categories,
        allowLocal: local,
        isCurrent: current,
      ),
    );
    if (result != null && current()) {
      setState(() {
        if (index == null) {
          cards.add(result);
        } else {
          cards[index] = result;
        }
      });
    }
  }

  void invalidate(Object? before, Object? after) {
    if (document != null && !identical(before, after) && !stale) {
      setState(() => stale = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(selectedCompanyProvider);
    ref.listen(selectedCompanyProvider, (p, n) => invalidate(p, n));
    ref.listen(
      sessionProvider,
      (p, n) => invalidate(p?.asData?.value, n.asData?.value),
    );
    ref.listen(
      localDatabaseProvider,
      (p, n) => invalidate(p?.asData?.value, n.asData?.value),
    );
    ref.listen(networkSettingsProvider, (p, n) => invalidate(p, n));
    final repo = ref.watch(storefrontRepositoryProvider);
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final local =
        db != null &&
        company != null &&
        [
          true,
          1,
        ].contains(LocalEntityStore(db).get('company', company)?['local_only']);
    final categories =
        ref.watch(categoriesProvider).asData?.value ??
        const <CatalogCategory>[];
    return Scaffold(
      appBar: AppBar(title: const Text('هوية المتجر والإعلانات')),
      body: stale
          ? const Center(
              child: Text(
                'تغيرت الشركة أو الجلسة أو مساحة العمل؛ أعد فتح الشاشة لحماية مسودة الشركة السابقة.',
              ),
            )
          : company == null
          ? const Center(child: Text('اختر شركة أولًا'))
          : !repo.mayWrite(company)
          ? const Center(
              child: Text('هذه الشاشة لمسؤول هوية الشركة المصرح له.'),
            )
          : ref
                .watch(storefrontProvider(company))
                .when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(storefrontProvider(company)),
                      child: const Text(
                        'تعذر تحميل هوية الشركة — إعادة القراءة',
                      ),
                    ),
                  ),
                  data: (value) {
                    if (document == null) load(value);
                    return _contents(local, categories);
                  },
                ),
    );
  }

  Widget _contents(
    bool local,
    List<CatalogCategory> categories,
  ) => AbsorbPointer(
    absorbing: busy,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'هوية موحدة لجميع عملاء الشركة، وليست تفضيلًا شخصيًا لكل مستخدم. الحفظ لا ينشئ منتجات أو معاملات.',
                ),
                const SizedBox(height: 16),
                _field(
                  title,
                  'العبارة الأساسية — فارغة لاستخدام العبارة الافتراضية',
                  120,
                ),
                _field(subtitle, 'العبارة أسفل العنوان', 240),
                _field(announcement, 'إعلان المتجر المتحرك', 240),
                _field(
                  primary,
                  'لون الشركة الأساسي — مثال #194C70',
                  7,
                  color: true,
                ),
                _field(
                  accent,
                  'لون الشركة المكمّل — مثال #E3BD44',
                  7,
                  color: true,
                ),
                SwitchListTile(
                  title: const Text('تفعيل حركة البطاقات والإعلان'),
                  subtitle: const Text(
                    'تُحترم إعدادات تقليل الحركة في الجهاز.',
                  ),
                  value: motion,
                  onChanged: (v) => setState(() => motion = v),
                ),
                const SizedBox(height: 12),
                Text(
                  'بطاقات العرض (${cards.length}/12)',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (var i = 0; i < cards.length; i++)
                  Card(
                    child: ListTile(
                      title: Text(cards[i].title),
                      subtitle: Text(cards[i].subtitle),
                      onTap: () => edit(local, categories, index: i),
                      trailing: Wrap(
                        children: [
                          IconButton(
                            tooltip: 'تحريك لأعلى',
                            onPressed: i == 0
                                ? null
                                : () => setState(
                                    () =>
                                        cards.insert(i - 1, cards.removeAt(i)),
                                  ),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'إزالة من العرض فقط',
                            onPressed: () => setState(() => cards.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: cards.length >= 12
                      ? null
                      : () => edit(local, categories),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة بطاقة مرتبطة بنوع منتجات'),
                ),
                TextButton.icon(
                  onPressed: () => context.push('/categories'),
                  icon: const Icon(Icons.category_outlined),
                  label: const Text('إدارة أنواع المنتجات وربطها بالكتالوج'),
                ),
                const Divider(height: 32),
                Text(
                  'صور خلفية تسجيل الدخول للويب',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'تُعرض فقط لهوية الشركة المختارة؛ يبقى الدخول العام دون اختيار شركة بخلفية محايدة. استخدم صورًا مرخصة بلا بيانات خاصة.',
                ),
                for (var i = 0; i < images.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      children: [
                        ImageReferenceField(
                          key: ObjectKey(images[i]),
                          controller: images[i],
                          allowLocal: local,
                          label: 'صورة الخلفية ${i + 1}',
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            images.removeAt(i).dispose();
                          }),
                          child: const Text('إزالة الصورة من العرض'),
                        ),
                      ],
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: images.length >= 4
                      ? null
                      : () =>
                            setState(() => images.add(TextEditingController())),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('إضافة صورة خلفية'),
                ),
                const SizedBox(height: 16),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (busy) const LinearProgressIndicator(),
                FilledButton.icon(
                  onPressed: uncertain ? null : () => save(local),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ هوية الشركة'),
                ),
                TextButton(
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('إعادة قراءة النسخة المحفوظة؟'),
                        content: const Text(
                          'ستُستبدل المسودة الحالية بالنسخة المقروءة دون إعادة إرسال الحفظ.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('رجوع'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('إعادة القراءة'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true && current()) {
                      setState(() {
                        final company = document!.company;
                        document = null;
                        uncertain = false;
                        error = null;
                        ref.invalidate(storefrontProvider(company));
                      });
                    }
                  },
                  child: const Text('إعادة القراءة دون إعادة إرسال'),
                ),
                OutlinedButton(
                  onPressed: () {
                    try {
                      final s = draft(local);
                      showDialog<void>(
                        context: context,
                        builder: (c) => Dialog(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: StorefrontCards(
                              settings: s,
                              companyName: 'معاينة هوية الشركة',
                              categories: categories,
                              onCategory: (_) => Navigator.pop(c),
                            ),
                          ),
                        ),
                      );
                    } catch (_) {
                      setState(
                        () =>
                            error = 'راجع الألوان والصور والنصوص قبل المعاينة.',
                      );
                    }
                  },
                  child: const Text('معاينة المسودة قبل الحفظ'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Widget _field(
    TextEditingController c,
    String label,
    int max, {
    bool color = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      maxLength: max,
      decoration: InputDecoration(labelText: label),
      validator: (v) => color && !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v ?? '')
          ? 'أدخل لونًا بصيغة #RRGGBB'
          : null,
    ),
  );
}
