import 'package:go_router/go_router.dart';

import 'local_partners_screen.dart';

List<RouteBase> localPartnerRoutes() => [
  GoRoute(
    path: '/admin/delivery-partners',
    builder: (_, _) => const LocalPartnersScreen(),
  ),
  GoRoute(
    path: '/admin/marketplace/local-sources',
    builder: (_, _) => const LocalPartnersScreen(kind: 'source'),
  ),
];
