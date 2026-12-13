import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'developer_contact_panel.dart';

/// Display identity only. Does not change package identity, credentials,
/// permissions, license entitlements or the number of existing companies.
abstract final class ProductIdentity {
  static const name = 'Yemen fast B2B';
  static const displayVersion = '3.1';
  static const rightsAr =
      'جميع الحقوق محفوظة لشركة يمن فاست للأنظمة وتخطيط المؤسسات';
  static const rightsEn = 'All rights reserved to Yemen fast erb';
  static const publisher = 'Yemen fast erb';
}

class ProductAboutScreen extends StatelessWidget {
  const ProductAboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final arabic = context.strings.isArabic;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(arabic ? 'حول التطبيق' : 'About the app')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Icon(
                          Icons.business_center_outlined,
                          size: 44,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(
                        ProductIdentity.name,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      arabic
                          ? 'الإصدار ${ProductIdentity.displayVersion}'
                          : 'Version ${ProductIdentity.displayVersion}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      arabic
                          ? 'منصة للأعمال وإدارة المؤسسات'
                          : 'A platform for business and enterprise management',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              arabic
                                  ? 'تطوير ونشر'
                                  : 'Developed and published by',
                              style: theme.textTheme.labelLarge,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              arabic
                                  ? 'شركة يمن فاست للأنظمة وتخطيط المؤسسات'
                                  : ProductIdentity.publisher,
                              style: theme.textTheme.titleMedium,
                            ),
                            if (arabic) ...[
                              const SizedBox(height: 6),
                              const Text(ProductIdentity.publisher),
                            ],
                            const Divider(height: 28),
                            Text(
                              arabic
                                  ? ProductIdentity.rightsAr
                                  : ProductIdentity.rightsEn,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    DeveloperContactPanel(arabic: arabic),
                    const SizedBox(height: 16),
                    Text(
                      arabic ? 'تخضع المكونات الخارجية لتراخيصها الخاصة.' : 'Third-party components remain subject to their respective licenses.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => showLicensePage(
                          context: context,
                          applicationName: ProductIdentity.name,
                          applicationVersion: ProductIdentity.displayVersion,
                          applicationLegalese: arabic
                              ? ProductIdentity.rightsAr
                              : ProductIdentity.rightsEn,
                        ),
                        icon: const Icon(Icons.description_outlined),
                        label: Text(
                          arabic ? 'إشعارات التراخيص' : 'License notices',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
