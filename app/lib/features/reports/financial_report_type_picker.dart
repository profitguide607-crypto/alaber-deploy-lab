part of 'financial_reports_screen.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _ReportTypePicker on _FinancialReportsScreenState {
  bool get _pointInTime =>
      _kind == 'balance-sheet' || _kind == 'customer-aging';

  Widget _typePicker(AppStrings s) => DropdownButtonFormField<String>(
    initialValue: _kind,
    decoration: InputDecoration(labelText: s.reportType),
    items: [
      DropdownMenuItem(value: 'trial-balance', child: Text(s.trialBalance)),
      DropdownMenuItem(value: 'profit-and-loss', child: Text(s.profitLoss)),
      DropdownMenuItem(
        value: 'sales-tax',
        child: Text(
          s.isArabic
              ? 'ضريبة المبيعات ومطابقة الدفتر'
              : 'Sales tax and ledger reconciliation',
        ),
      ),
      DropdownMenuItem(value: 'balance-sheet', child: Text(s.balanceSheet)),
      DropdownMenuItem(
        value: 'customer-aging',
        child: Text(
          s.isArabic
              ? 'أعمار الرصيد بتاريخ القيد — محلي'
              : 'Posting-date balance aging — local',
        ),
      ),
    ],
    onChanged: (value) => setState(() {
      _kind = value ?? _kind;
      _costCenterId = null;
      _customerId = null;
      _report = null;
    }),
  );
}
