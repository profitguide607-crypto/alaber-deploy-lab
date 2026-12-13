import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

const nativeBranchId = '$localScopeCompany:z-branch';
const nativeDepartmentId = '$localScopeCompany:a-department';
void seedNativeCostCenters(NativeDefinitionFixture fixture) {
  final store = fixture.native.scope.store;
  for (final branch in [false, true]) {
    final id = branch ? nativeBranchId : nativeDepartmentId;
    store.put(
      type: 'cost_center',
      id: id,
      payload: {
        'id': id,
        '_company': localScopeCompany,
        'company_id': localScopeCompany,
        'code': branch ? 'BRANCH' : 'DEPT',
        'name_ar': branch ? 'فرع محلي' : 'قسم محلي',
        'name_en': branch ? 'Local branch' : 'Local department',
        'center_type': branch ? 'branch' : 'department',
        'parent_id': branch ? null : nativeBranchId,
        'is_active': 1,
        'created_by': localScopeOwner,
        'local_pending': false,
        'note': 'original definition retained',
      },
    );
  }
  store.put(
    type: 'warehouse',
    id: localScopeWarehouse,
    payload: {
      ...store.get('warehouse', localScopeWarehouse)!,
      'cost_center_id': nativeBranchId,
    },
  );
}
