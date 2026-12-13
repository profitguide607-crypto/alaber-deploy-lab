import '../../core/localization/app_strings.dart';
import '../../core/widgets/header_tools.dart';

import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/session/session_providers.dart';
import 'search_remote.dart';
import 'search_details.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import 'search_models.dart';
import 'search_providers.dart';
import 'search_registry.dart';

Future<SearchHit?> openSearch(
  BuildContext context, {
  String text = '',
  String? topic,
  bool lockTopic = false,
  bool pickResult = false,
}) => Navigator.of(context).push<SearchHit>(
  MaterialPageRoute(
    builder: (_) => SearchScreen(
      initialText: text,
      initialTopic: topic,
      lockTopic: lockTopic,
      pickResult: pickResult,
    ),
  ),
);

class SearchButton extends ConsumerWidget {
  const SearchButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null ||
        !user.isActive ||
        user.isGuest ||
        user.mustChangePassword) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: context.strings.isArabic
          ? 'البحث الشامل'
          : 'Search across the app',
      onPressed: () => openSearch(context),
      icon: const Icon(Icons.search, size: 20),
    );
  }
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({
    super.key,
    this.initialText = '',
    this.initialTopic,
    this.lockTopic = false,
    this.pickResult = false,
  });
  final String initialText;
  final String? initialTopic;
  final bool lockTopic, pickResult;
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final text = TextEditingController(text: widget.initialText);
  late String? topic = widget.initialTopic;
  final category = TextEditingController();
  CancelToken? cancel;
  DateTime? from, to;
  Timer? timer;
  SearchPage? page;
  String? error;
  bool loading = false;
  int generation = 0, offset = 0;
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_run);
  }

  @override
  void dispose() {
    timer?.cancel();
    text.dispose();
    category.dispose();
    cancel?.cancel();
    generation++;
    super.dispose();
  }

  void _changed() {
    timer?.cancel();
    cancel?.cancel();
    generation++;
    offset = 0;
    timer = Timer(const Duration(milliseconds: 300), _run);
  }

  Future<void> _run({bool remote = false}) async {
    final current = ++generation;
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
      page = null;
    });
    try {
      final service = await ref.read(localSearchProvider.future);
      final request = SearchRequest(
        company: service.company,
        text: text.text,
        topic: topic,
        from: from,
        to: to,
        category: category.text.trim().isEmpty ? null : category.text.trim(),
        offset: offset,
      );
      cancel?.cancel();
      cancel = CancelToken();
      final user = ref.read(sessionProvider).asData?.value;
      final results = remote
          ? await SearchRemote(ref.read(dioProvider)).search(
              request,
              networkAllowed:
                  ref.read(networkSettingsProvider).allowsNetwork &&
                  user?.isLocalOnly != true,
              cancelToken: cancel,
            )
          : service.search(request);
      if (!mounted ||
          current != generation ||
          ref.read(selectedCompanyProvider) != service.company) {
        return;
      }
      setState(() {
        page = results;
        loading = false;
      });
    } catch (_) {
      if (mounted && current == generation) {
        setState(() {
          loading = false;
          error =
              'تعذر البحث. تحقق من اختيار الشركة وصلاحياتك أو نطاق التاريخ.';
        });
      }
    }
  }

  Future<void> _date(bool start) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? from : to) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        from = picked;
      } else {
        to = picked;
      }
    });
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(localSearchProvider, (_, next) {
      generation++;
      timer?.cancel();
      if (mounted) {
        setState(() {
          page = null;
        });
        scheduleMicrotask(_run);
      }
    });
    final service = ref.watch(localSearchProvider).asData?.value;
    final available = searchSpecs
        .where((s) => service?.allowedTopics.contains(s.topic) ?? false)
        .toList();
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('البحث الشامل'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: text,
                    autofocus: true,
                    onChanged: (_) => _changed(),
                    decoration: const InputDecoration(
                      labelText: 'ابحث بالاسم أو الرقم أو المرجع',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey('${service?.company}:$topic'),
                          initialValue: available.any((s) => s.topic == topic)
                              ? topic
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'موضوع البحث',
                          ),
                          items: [
                            if (!widget.lockTopic)
                              const DropdownMenuItem(
                                value: '',
                                child: Text(
                                  'كل البيانات المصرح بها',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            for (final s in available)
                              DropdownMenuItem(
                                value: s.topic,
                                child: Text(
                                  s.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: widget.lockTopic
                              ? null
                              : (v) {
                                  setState(() => topic = v == '' ? null : v);
                                  _changed();
                                },
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => _date(true),
                        child: Text(
                          from == null
                              ? 'من تاريخ'
                              : from!.toIso8601String().substring(0, 10),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => _date(false),
                        child: Text(
                          to == null
                              ? 'إلى تاريخ'
                              : to!.toIso8601String().substring(0, 10),
                        ),
                      ),
                      IconButton(
                        tooltip: 'مسح فلاتر التاريخ',
                        onPressed: () {
                          setState(() {
                            from = null;
                            to = null;
                          });
                          _changed();
                        },
                        icon: const Icon(Icons.filter_alt_off),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: category,
                          onChanged: (_) => _changed(),
                          decoration: const InputDecoration(
                            labelText: 'معرّف التصنيف (اختياري للمنتجات)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'بحث محلي الآن',
                        onPressed: () => _run(),
                        icon: const Icon(Icons.storage),
                      ),
                      IconButton(
                        tooltip: 'بحث في السيرفر عند توفر اتصال مصرح به',
                        onPressed:
                            ref.watch(networkSettingsProvider).allowsNetwork &&
                                ref
                                        .watch(sessionProvider)
                                        .asData
                                        ?.value
                                        ?.isLocalOnly !=
                                    true
                            ? () => _run(remote: true)
                            : null,
                        icon: const Icon(Icons.cloud_outlined),
                      ),
                    ],
                  ),
                  Text(
                    page?.remote == true
                        ? 'نتائج السيرفر — لا تُحفظ تلقائياً محلياً'
                        : 'نتائج محلية من قاعدة الجهاز فقط',
                  ),
                  if (loading) const LinearProgressIndicator(),
                  if (error != null) Text(error!),
                  if (page != null) Text('${page!.total} نتيجة'),
                  Expanded(
                    child: ListView(
                      children: [
                        if (page != null && page!.items.isEmpty)
                          const ListTile(title: Text('لا توجد نتائج مطابقة')),
                        for (final hit in page?.items ?? <SearchHit>[])
                          Card(
                            child: ListTile(
                              title: Text(hit.title),
                              subtitle: Text(
                                '${searchSpec(hit.topic).label} · ${hit.subtitle}',
                              ),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: () {
                                if (widget.pickResult) {
                                  Navigator.pop(context, hit);
                                } else {
                                  showSearchDetails(context, hit);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (page != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton(
                          onPressed: offset == 0
                              ? null
                              : () {
                                  offset = (offset - 30).clamp(0, 10000);
                                  _run();
                                },
                          child: const Text('السابق'),
                        ),
                        TextButton(
                          onPressed: offset + 30 >= page!.total
                              ? null
                              : () {
                                  offset += 30;
                                  _run();
                                },
                          child: const Text('التالي'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
