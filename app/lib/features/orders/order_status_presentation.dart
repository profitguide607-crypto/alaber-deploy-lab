String orderStatusLabel(String status, {required bool arabic}) =>
    switch (status) {
      'pending' || 'pending_approval' =>
        arabic ? 'بانتظار الموافقة' : 'Awaiting approval',
      'confirmed' || 'approved' =>
        arabic ? 'تم اعتماد الطلب' : 'Order approved',
      'processing' || 'preparing' =>
        arabic ? 'قيد التجهيز' : 'Preparing',
      'shipped' => arabic ? 'تم الشحن' : 'Shipped',
      'delivered' => arabic ? 'تم التسليم' : 'Delivered',
      _ => status,
    };
