part of 'app.dart';

class AlAberApp extends ConsumerWidget {
  const AlAberApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(syncRuntimeProvider);
    ref.watch(syncChangeWatchProvider);
    ref.watch(nativeHostProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);
    final prefsAsync = ref.watch(accountPreferencesProvider);
    return MaterialApp.router(
      title: 'Yemen fast',
      builder: (context, child) {
        Widget? content = child ?? const SizedBox.shrink();
        if (previewEnabled) content = PreviewNotice(child: content);
        // تم تثبيت مقياس الخط المحفوظ (85–130%) على مستوى التطبيق كله،
        // فيكبر النص ويصغر مع الإعداد ومع حجم الشاشة بقياس خطي آمن.
        final rawScale = prefsAsync.asData?.value.all['font_scale'];
        if (rawScale == null) return content;
        final clamped = ((rawScale as num).toDouble()).clamp(0.85, 1.3);
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(clamped)),
          child: content,
        );
      },
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      locale: locale,
      restorationScopeId: 'alaber-app',
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        CountryLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}


/// شاشة تظهر بدل الاستجابة الصامتة حين يمنع الحارس مسارًا لا صلاحية للمستخدم فيها.
/// لا تعرض أي بيانات — إشعار فقط مع مخرج واضح للرئيسية والحساب.
class NoPermissionScreen extends StatelessWidget {
  const NoPermissionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(arabic ? 'لا تملك صلاحية' : 'No permission')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 56),
            const SizedBox(height: 16),
            Text(
              arabic
                  ? 'لا تملك صلاحية الوصول إلى هذه الشاشة. تواصل مع مالك المساحة لمنحك الصلاحية المطلوبة.'
                  : 'You do not have permission to open this screen. Ask the workspace owner for access.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => context.go('/account'),
              icon: const Icon(Icons.account_circle_outlined),
              label: Text(arabic ? 'حسابي' : 'My account'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go('/catalog'),
              child: Text(arabic ? 'المتجر' : 'Store'),
            ),
          ],
        ),
      ),
    );
  }
}
