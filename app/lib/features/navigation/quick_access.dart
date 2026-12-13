import 'package:flutter/material.dart';

/// مدخل تنقّل موحّد للشاشات التي كانت مبنية لكن غير موصولة بالواجهة.
/// يوحّد الشكل (أيقونة + عنوان + وصف + شارة "جديد") ويحترم RTL والثيم الحالي.
class QuickAccessTile extends StatelessWidget {
  const QuickAccessTile({
    super.key,
    required this.icon,
    required this.titleAr,
    required this.titleEn,
    required this.subtitleAr,
    required this.subtitleEn,
    required this.onTap,
    this.isNew = false,
  });

  final IconData icon;
  final String titleAr;
  final String titleEn;
  final String subtitleAr;
  final String subtitleEn;
  final VoidCallback onTap;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          child: Icon(icon),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                arabic ? titleAr : titleEn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isNew)
              Container(
                margin: const EdgeInsetsDirectional.only(start: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  arabic ? 'جديد' : 'New',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                ),
              ),
          ],
        ),
        subtitle: Text(
          arabic ? subtitleAr : subtitleEn,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Icon(
          Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_left
              : Icons.chevron_right,
        ),
        onTap: onTap,
      ),
    );
  }
}
