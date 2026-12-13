import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/purchasing/purchasing_repository.dart';
import 'package:app/features/purchasing/purchasing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ApproverSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'purchase-reviewer',
    email: 'reviewer@example.test',
    companyRoles: {
      'company-a': CompanyRoleScope(permissions: ['marketplace:approve']),
    },
  );
}

class _SelectedCompanyController extends SelectedCompanyController {
  @override
  String? build() => 'company-a';
}

void main() {
  test('purchase approval recognizes canonical and legacy pending states', () {
    expect(isPurchaseOrderAwaitingApprovalStatus('pending_approval'), isTrue);
    expect(isPurchaseOrderAwaitingApprovalStatus('submitted'), isTrue);
    expect(isPurchaseOrderAwaitingApprovalStatus('draft'), isFalse);
    expect(isPurchaseOrderAwaitingApprovalStatus('approved'), isFalse);
    expect(isPurchaseOrderAwaitingApprovalStatus(null), isFalse);
  });

  testWidgets(
    'approver-only sees pending action without purchase creation controls',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_ApproverSessionController.new),
            selectedCompanyProvider.overrideWith(
              _SelectedCompanyController.new,
            ),
            companiesProvider.overrideWith(
              (ref) async => const <StoreCompany>[
                StoreCompany(
                  id: 'company-a',
                  nameAr: 'شركة A',
                  nameEn: 'Company A',
                  currency: 'JOD',
                ),
              ],
            ),
            purchaseOrdersProvider('company-a').overrideWith(
              (ref) async => const <Map<String, dynamic>>[
                {
                  'id': 'order-1',
                  'order_number': 'PO-1',
                  'supplier_name': 'Supplier One',
                  'status': 'pending_approval',
                  'currency': 'JOD',
                },
              ],
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            home: PurchasingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PO-1 · Supplier One'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Create purchase order'), findsNothing);
      expect(find.text('Supplier statement'), findsNothing);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Submit for approval'), findsNothing);
    },
  );
}
