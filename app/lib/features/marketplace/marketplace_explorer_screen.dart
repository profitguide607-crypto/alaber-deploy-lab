import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/session/session_providers.dart';
import 'marketplace_repository.dart';
import 'marketplace_labels.dart';

import 'package:go_router/go_router.dart';

class MarketplaceExplorerScreen extends ConsumerStatefulWidget {
  const MarketplaceExplorerScreen({super.key});

  @override
  ConsumerState<MarketplaceExplorerScreen> createState() =>
      _MarketplaceExplorerScreenState();
}

class _MarketplaceExplorerScreenState
    extends ConsumerState<MarketplaceExplorerScreen> {
  String? _listingMode;
  String? _fulfillmentMode;
  int? _minUnits;
  int? _maxUnits;
  late Future<List<Map<String, dynamic>>> _future;
  String? _loadedCompany;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load(ref.read(selectedCompanyProvider));
  }

  void _load(String? companyId) {
    if (companyId == null || companyId == _loadedCompany && _future != _empty) {
      return;
    }
    _loadedCompany = companyId;
    _future = ref
        .read(marketplaceRepositoryProvider)
        .listings(
          companyId,
          listingMode: _listingMode,
          fulfillmentMode: _fulfillmentMode,
          minUnits: _minUnits,
          maxUnits: _maxUnits,
        );
  }

  Future<void> _refresh(String companyId) async {
    setState(() {
      _future = ref
          .read(marketplaceRepositoryProvider)
          .listings(
            companyId,
            listingMode: _listingMode,
            fulfillmentMode: _fulfillmentMode,
            minUnits: _minUnits,
            maxUnits: _maxUnits,
          );
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).asData?.value;
    final companyId = ref.watch(selectedCompanyProvider);
    if (companyId == null ||
        session?.hasPermissionFor(companyId, 'marketplace:manage') != true) {
      return Scaffold(
        body: Center(child: Text(context.strings.permissionDenied)),
      );
    }
    final strings = context.strings;
    _load(companyId);
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(strings.marketplaceExplorer),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          return RefreshIndicator(
            onRefresh: () => _refresh(companyId),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                _intro(strings),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.push('/admin/marketplace/local-sources'),
                  icon: const Icon(Icons.add_business_outlined),
                  label: Text(
                    strings.isArabic
                        ? 'إدارة الشركاء والمصادر المحلية'
                        : 'Manage local sourcing partners',
                  ),
                ),
                const SizedBox(height: 18),
                _filters(strings, wide, companyId),
                const SizedBox(height: 18),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return _message(strings.marketplaceLoadError);
                    }
                    final items = snapshot.data ?? const [];
                    if (items.isEmpty) {
                      return _message(strings.marketplaceEmpty);
                    }
                    return _grid(items, wide, strings);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _intro(AppStrings strings) => Card(
    color: AberPalette.navy,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.marketplaceSubtitle,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AberPalette.gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  MarketplaceLabels(arabic: strings.isArabic).purpose,
                  style: const TextStyle(color: Colors.white, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.marketplaceFactsNotice,
                  style: const TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ),
          ),
          const Icon(Icons.hub_outlined, color: AberPalette.gold, size: 54),
        ],
      ),
    ),
  );

  Widget _filters(AppStrings strings, bool wide, String companyId) {
    final labels = MarketplaceLabels(arabic: strings.isArabic);
    final content = [
      _select(
        strings.marketplaceListingType,
        _listingMode,
        labels.listingModes,
        (value) {
          setState(() => _listingMode = value);
          _refresh(companyId);
        },
      ),
      _select(
        strings.marketplaceFulfillment,
        _fulfillmentMode,
        labels.fulfillmentModes,
        (value) {
          setState(() => _fulfillmentMode = value);
          _refresh(companyId);
        },
      ),
      _numberField(strings.marketplaceMinMoq, _minUnits, (value) {
        setState(() => _minUnits = int.tryParse(value));
        _refresh(companyId);
      }),
      _numberField(strings.marketplaceMaxMoq, _maxUnits, (value) {
        setState(() => _maxUnits = int.tryParse(value));
        _refresh(companyId);
      }),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(spacing: 12, runSpacing: 12, children: content),
      ),
    );
  }

  Widget _select(
    String label,
    String? value,
    Map<String, String> values,
    ValueChanged<String?> onChanged,
  ) => SizedBox(
    width: 210,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<String>(value: null, child: Text(context.strings.all)),
        ...values.entries.map(
          (entry) =>
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ),
      ],
      onChanged: onChanged,
    ),
  );

  Widget _numberField(
    String label,
    int? value,
    ValueChanged<String> onChanged,
  ) => SizedBox(
    width: 150,
    child: TextFormField(
      initialValue: value?.toString(),
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
      onFieldSubmitted: onChanged,
    ),
  );

  Widget _grid(
    List<Map<String, dynamic>> items,
    bool wide,
    AppStrings strings,
  ) => GridView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: wide ? 3 : 1,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: wide ? 1.45 : 2.4,
    ),
    itemCount: items.length,
    itemBuilder: (context, index) => _listingCard(items[index], strings),
  );

  Widget _listingCard(Map<String, dynamic> item, AppStrings strings) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.inventory_2_outlined, color: AberPalette.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item['external_listing_id']?.toString() ??
                      strings.marketplaceUnlinked,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(item['partner_name']?.toString() ?? strings.unknown),
          Text(
            item['source_name']?.toString() ?? strings.marketplaceDirectSource,
          ),
          const Spacer(),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Chip(
                label: Text(
                  MarketplaceLabels(arabic: strings.isArabic)
                      .listing(item['listing_mode']),
                ),
              ),
              Chip(
                label: Text(
                  '${strings.marketplaceMoq}: ${item['min_units'] ?? strings.unknown}',
                ),
              ),
              if (MarketplaceLabels.supportsLotTracking(
                item['expiry_capability'],
              ))
                Chip(label: Text(strings.marketplaceExpiryAvailable)),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(36),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  static final Future<List<Map<String, dynamic>>> _empty = Future.value(
    const [],
  );
}
