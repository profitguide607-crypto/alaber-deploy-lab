part of 'catalog_hub_screen.dart';

extension _CatalogHubReports on _CatalogHubScreenState {
  // ------------------------------------------------------------------ TAB 2
  Widget _stockTab(CatalogEngineRepository repo) {
    if (_companyId == null) {
      return const Center(
        child: Text(
          'اختر شركة واحدة لعرض المخزون والقيود؛ لا تجمع بيانات الشركات.',
        ),
      );
    }
    if (!repo.canReadStockFinancials(_companyId)) {
      return const Center(
        child: Text(
          'تقييم المخزون والقيود يتطلب صلاحية قراءة المحاسبة للشركة.',
        ),
      );
    }
    final List<StockMove> moves = repo.readStockMoves(_companyId);
    return Column(
      children: <Widget>[
        for (final total in repo.readJournalTotals(_companyId).entries)
          ListTile(
            dense: true,
            title: Text(
              '${total.key} · مدين ${total.value['debit']} · دائن ${total.value['credit']}',
            ),
            subtitle: Text(
              !RegExp(r'^[A-Z]{3}$').hasMatch(total.key)
                  ? 'عملة غير موثقة — يلزم مراجعة القيد'
                  : total.value['debit'] == total.value['credit']
                  ? 'متوازن بهذه العملة فقط'
                  : 'تحذير: غير متوازن بهذه العملة',
            ),
            trailing: const Icon(Icons.balance_outlined),
          ),
        const Divider(height: 1),
        Expanded(
          child: moves.isEmpty
              ? const Center(child: Text('لا حركات مخزون بعد'))
              : ListView.separated(
                  itemCount: moves.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int i) {
                    final StockMove m = moves[i];
                    return ListTile(
                      dense: true,
                      title: Text(
                        '${m.kind.name} · ${m.quantity} × ${m.unitCost} ${m.currency}',
                      ),
                      subtitle: Text(
                        '${m.warehouseId} · ${m.at.toIso8601String().split("T").first}',
                      ),
                      trailing: Text(
                        '${m.signedQty > 0 ? "+" : ""}${m.signedQty}',
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ TAB 3
  Widget _numbersTab(CatalogEngineRepository repo) {
    final Map<String, dynamic> dash = repo.dashboard(companyId: _companyId);
    final balances = {
      for (final currency in repo.readJournalTotals(_companyId).keys)
        currency: repo.readTrialBalance(_companyId, currency),
    };
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            _metric('منتجات', '${dash['total']}'),
            _metric('منشورة', '${dash['published']}'),
            _metric('نفدت', '${dash['outOfStock']}'),
            _metric('قاربت النفاد', '${dash['lowStock']}'),
          ],
        ),
        const SizedBox(height: 12),
        if (!repo.canReadStockFinancials(_companyId))
          const Text('اختر شركة واحدة بصلاحية قراءة المحاسبة لعرض الأرصدة.'),
        const Text(
          'أرصدة الحسابات من القيود المرحّلة',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        if (balances.isEmpty) const Text('لا قيود بعد'),
        for (final balance in balances.entries) ...[
          Text('العملة: ${balance.key}'),
          for (final e in balance.value.entries)
            ListTile(
              dense: true,
              title: Text('حساب ${e.key}'),
              trailing: Text('${e.value} ${balance.key}'),
            ),
        ],
      ],
    );
  }

  Widget _metric(String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}
