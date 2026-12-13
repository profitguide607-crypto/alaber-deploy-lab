/// These endpoints have no offline/idempotent mutation contract. A sent
/// request is either explicitly acknowledged or requires original-record review.
enum CostCenterOutcome { acknowledged }

class CostCenterUncertain implements Exception {
  const CostCenterUncertain();
  @override
  String toString() => 'cost_center_original_result_requires_review';
}

abstract final class CostCenterAcknowledgement {
  static Map<String, dynamic> requireMap(Object? data, String company) {
    if (data is! Map ||
        data['company_id'] != null && data['company_id'] != company ||
        data['companyId'] != null && data['companyId'] != company) {
      throw const CostCenterUncertain();
    }
    return Map<String, dynamic>.from(data);
  }

  static void create(Object? data, String company, Map<String, dynamic> body) {
    final row = requireMap(data, company);
    if (row['company_id'] != company ||
        row['id'] is! String ||
        (row['id'] as String).isEmpty ||
        row['code'] != body['code'] ||
        row['name_ar'] != body['nameAr'] ||
        row['name_en'] != body['nameEn'] ||
        row['center_type'] != body['centerType'] ||
        row['parent_id'] != body['parentId'] ||
        ![true, 1].contains(row['is_active'])) {
      throw const CostCenterUncertain();
    }
  }

  static void assignment(
    Object? data,
    String company,
    String warehouse,
    String? center,
  ) {
    final row = requireMap(data, company);
    if (row['companyId'] != company ||
        row['warehouseId'] != warehouse ||
        !row.containsKey('costCenterId') ||
        row['costCenterId'] != center) {
      throw const CostCenterUncertain();
    }
  }

  static void access(
    Object? data,
    String company,
    String center,
    String user,
    bool revoke,
  ) {
    final row = requireMap(data, company);
    if (row['companyId'] != company ||
        row['costCenterId'] != center ||
        row['userId'] != user ||
        row['status'] != (revoke ? 'revoked' : 'granted')) {
      throw const CostCenterUncertain();
    }
  }
}
