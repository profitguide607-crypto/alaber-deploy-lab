import 'package:flutter/material.dart';

Future<Map<String, dynamic>?> showCreateAccountDialog(
  BuildContext context,
  List<Map<String, dynamic>> accounts, {
  List<String> currencyCodes = const [],
}) => showDialog<Map<String, dynamic>>(
  context: context,
  builder: (_) =>
      _CreateAccountDialog(accounts: accounts, currencyCodes: currencyCodes),
);

class _CreateAccountDialog extends StatefulWidget {
  const _CreateAccountDialog({
    required this.accounts,
    required this.currencyCodes,
  });
  final List<String> currencyCodes;
  final List<Map<String, dynamic>> accounts;
  @override
  State<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends State<_CreateAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameAr = TextEditingController();
  final _nameEn = TextEditingController();
  String? _parentId;
  String _type = 'asset';
  String _normalBalance = 'debit';
  bool _isPosting = true;
  final Set<String> _currencies = {};
  String? _currencyError;

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إضافة حساب فرعي أو تحليلي'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _parentId,
              decoration: const InputDecoration(labelText: 'الحساب الأب'),
              items: widget.accounts
                  .where(
                    (row) =>
                        row['is_active'] != 0 &&
                        row['is_active'] != false &&
                        row['is_posting'] != 1 &&
                        row['is_posting'] != true,
                  )
                  .map(
                    (row) => DropdownMenuItem(
                      value: row['id']?.toString(),
                      child: Text(
                        '${row['code']} · ${row['name_ar'] ?? row['name_en'] ?? ''} (${row['account_type'] ?? ''})',
                      ),
                    ),
                  )
                  .toList(),
              validator: (value) => value == null ? 'اختر الحساب الأب' : null,
              onChanged: (value) => setState(() {
                _parentId = value;
                final parent = widget.accounts
                    .cast<Map<String, dynamic>?>()
                    .firstWhere(
                      (row) => row?['id']?.toString() == value,
                      orElse: () => null,
                    );
                if (parent?['account_type'] is String) {
                  _type = parent!['account_type'].toString();
                }
              }),
            ),
            if (_parentId != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'سيُقترح الرقم التالي تلقائياً من نطاق الأب: ${_suggestedCode(_parentId!)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            TextFormField(
              controller: _nameAr,
              decoration: const InputDecoration(
                labelText: 'اسم الحساب بالعربية',
              ),
              validator: _required,
            ),
            TextFormField(
              controller: _nameEn,
              decoration: const InputDecoration(
                labelText: 'اسم الحساب بالإنجليزية',
              ),
              validator: _required,
            ),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'نوع الحساب'),
              items: const [
                DropdownMenuItem(value: 'asset', child: Text('أصول')),
                DropdownMenuItem(value: 'liability', child: Text('خصوم')),
                DropdownMenuItem(value: 'equity', child: Text('حقوق ملكية')),
                DropdownMenuItem(value: 'revenue', child: Text('إيرادات')),
                DropdownMenuItem(value: 'expense', child: Text('مصروفات')),
              ],
              onChanged: (value) => setState(() => _type = value ?? _type),
            ),
            DropdownButtonFormField<String>(
              initialValue: _normalBalance,
              decoration: const InputDecoration(labelText: 'الرصيد الطبيعي'),
              items: const [
                DropdownMenuItem(value: 'debit', child: Text('مدين')),
                DropdownMenuItem(value: 'credit', child: Text('دائن')),
              ],
              onChanged: (value) =>
                  setState(() => _normalBalance = value ?? _normalBalance),
            ),
            if (_isPosting) ...[
              const SizedBox(height: 12),
              const Text('عملات الحساب — لكل عملة رصيد مستقل في الحساب نفسه'),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final code in widget.currencyCodes)
                    FilterChip(
                      label: Text(code),
                      selected: _currencies.contains(code),
                      onSelected: (selected) => setState(() {
                        selected
                            ? _currencies.add(code)
                            : _currencies.remove(code);
                        _currencyError = null;
                      }),
                    ),
                ],
              ),
              if (_currencyError != null) Text(_currencyError!),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('حساب تحليلي قابل للترحيل'),
              value: _isPosting,
              onChanged: (value) => setState(() => _isPosting = value),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _submit, child: const Text('إنشاء')),
    ],
  );

  String? _required(String? value) =>
      value == null || value.trim().length < 2 ? 'هذا الحقل مطلوب' : null;
  String _suggestedCode(String parentId) {
    final parent = widget.accounts.firstWhere(
      (row) => row['id']?.toString() == parentId,
    );
    final parentCode = int.tryParse('${parent['code']}');
    if (parentCode == null) return 'يحدده السيرفر بأمان';
    final siblings = widget.accounts
        .where((row) => row['parent_account_id']?.toString() == parentId)
        .map((row) => int.tryParse('${row['code']}'))
        .whereType<int>();
    final step = parent['parent_account_id'] == null ? 100 : 1;
    return '${[parentCode + step, ...siblings.map((code) => code + step)].reduce((a, b) => a > b ? a : b)}';
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_isPosting && widget.currencyCodes.isNotEmpty && _currencies.isEmpty) {
      setState(
        () => _currencyError =
            'اختر عملة واحدة على الأقل.',
      );
      return;
    }
    Navigator.pop(context, {
      'nameAr': _nameAr.text.trim(),
      'nameEn': _nameEn.text.trim(),
      'accountType': _type,
      'normalBalance': _normalBalance,
      'parentAccountId': _parentId,
      'isPosting': _isPosting,
      'currencyMode': 'multi',
      '_initialCurrencies': _isPosting ? _currencies.toList() : <String>[],
    });
  }
}
