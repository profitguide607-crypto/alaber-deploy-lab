import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_models.dart';
import 'package:app/features/catalog/storefront_settings.dart';
import 'package:app/features/catalog/storefront_cards.dart';
import 'package:app/features/catalog/storefront_card_editor.dart';

// Inert value/component tests only. No DB, API, company mutation or business act.
void main() {
  Map<String, dynamic> card({String id = 'a', String category = 'type-a'}) => {
    'id': id,
    'title': 'نوع منتجات محفوظ',
    'categoryId': category,
  };
  test(
    'neutral defaults are presentation only and empty catalog has no cards',
    () {
      final s = StorefrontSettings.parse({}, local: false);
      expect(s.cards, isEmpty);
      expect(s.loginImages, isEmpty);
      expect(s.title, isEmpty);
    },
  );
  test('settings round trip detaches immutable card and image lists', () {
    final raw = {
      'cards': [card()],
      'loginImages': ['https://example.org/image.png'],
    };
    final s = StorefrontSettings.parse(raw, local: false);
    (raw['cards'] as List).clear();
    expect(s.cards.length, 1);
    expect(() => s.cards.clear(), throwsUnsupportedError);
    expect(() => s.loginImages.clear(), throwsUnsupportedError);
    expect(
      StorefrontSettings.parse(s.toJson(), local: false).toJson(),
      s.toJson(),
    );
  });
  final invalid = <String, dynamic>{
    'list': [],
    'null': null,
    'unknown field': {'script': 'x'},
    'wrong title': {'title': 7},
    'long title': {'title': 'x' * 121},
    'long subtitle': {'subtitle': 'x' * 241},
    'control text': {'announcement': 'x\u0000'},
    'bidi override': {'title': 'x\u202E'},
    'bad primary': {'primary': 'red'},
    'bad accent': {'accent': '#abcd'},
    'wrong motion': {'motion': 1},
    'too many cards': {'cards': List.generate(13, (i) => card(id: 'a$i'))},
    'too many login images': {'loginImages': List.filled(5, '')},
    'unknown card key': {
      'cards': [
        {...card(), 'price': 2},
      ],
    },
    'duplicate IDs': {
      'cards': [card(), card()],
    },
    'invalid card ID': {
      'cards': [card(id: 'a/b')],
    },
    'empty card title': {
      'cards': [
        {...card(), 'title': ' '},
      ],
    },
    'javascript image': {
      'loginImages': ['javascript:alert(1)'],
    },
    'http image': {
      'loginImages': ['http://example.org/a.png'],
    },
    'credential image': {
      'loginImages': ['https://user:secret@example.org/a.png'],
    },
    'signed URL': {
      'loginImages': ['https://example.org/a.png?token=secret'],
    },
    'fragment URL': {
      'loginImages': ['https://example.org/a.png#secret'],
    },
    'cloud base64': {
      'loginImages': ['data:image/png;base64,eA=='],
    },
  };
  for (final row in invalid.entries) {
    test(
      'rejects ${row.key}',
      () => expect(
        () => StorefrontSettings.parse(row.value, local: false),
        throwsFormatException,
      ),
    );
  }
  test('local image validation rejects broken bytes and SVG', () {
    for (final image in [
      'data:image/png;base64,eA==',
      'data:image/svg+xml;base64,eA==',
    ]) {
      expect(
        () => StorefrontSettings.image(image, true),
        throwsFormatException,
      );
    }
  });
  for (final value in ['pending', 'local_pending', 'requires_online_commit']) {
    test(
      'readback rejects $value',
      () => expect(
        () => StorefrontDocument.parse(
          {'companyId': 'c', 'revision': 1, 'settings': {}, value: true},
          'c',
          local: true,
        ),
        throwsFormatException,
      ),
    );
  }
  for (final row in [
    <String, dynamic>{'companyId': 'other', 'revision': 1, 'settings': {}},
    {'companyId': 'c', 'revision': -1, 'settings': {}},
    {'companyId': 'c', 'revision': 1.2, 'settings': {}},
    {'companyId': 'c', 'revision': 9007199254740992, 'settings': {}},
  ]) {
    test(
      'document rejects malformed identity/revision ${jsonEncode(row)}',
      () => expect(
        () => StorefrontDocument.parse(row, 'c', local: true),
        throwsFormatException,
      ),
    );
  }
  test('accepted public document has no actor or credential properties', () {
    final d = StorefrontDocument.parse(
      {'companyId': 'c', 'revision': 2, 'settings': {}},
      'c',
      local: false,
    );
    expect(d.toJson().keys.toSet(), {'companyId', 'revision', 'settings'});
  });
  for (final color in ['#FFFFFF', '#000000', '#194C70', '#E3BD44']) {
    test('foreground passes 4.5 contrast on $color', () {
      final bg = storefrontColor(color), fg = storefrontForeground(bg);
      final a = bg.computeLuminance(), b = fg.computeLuminance();
      expect(
        ((a > b ? a : b) + .05) / ((a < b ? a : b) + .05),
        greaterThanOrEqualTo(4.5),
      );
    });
  }
  const category = CatalogCategory(
    id: 'type-a',
    slug: 'stored-type',
    nameAr: 'نوع حقيقي',
    nameEn: 'Stored type',
  );
  Widget host(Widget child, {double scale = 1, bool reduced = true}) =>
      MaterialApp(
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: Directionality(textDirection: TextDirection.rtl, child: body!),
        ),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      );
  testWidgets('neutral cards never create fake product types', (t) async {
    await t.pumpWidget(
      host(
        StorefrontCards(
          settings: const StorefrontSettings(motion: false),
          companyName: '',
          categories: const [],
          onCategory: (_) => fail('no types'),
        ),
      ),
    );
    expect(find.byIcon(Icons.category_outlined), findsNothing);
    expect(find.text('مواد غذائية'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('category card passes the actual catalog slug', (t) async {
    String? selected;
    await t.pumpWidget(
      host(
        StorefrontCards(
          settings: const StorefrontSettings(motion: false),
          companyName: 'شركة',
          categories: const [category],
          onCategory: (s) => selected = s,
        ),
      ),
    );
    await t.tap(find.text('Stored type'));
    expect(selected, 'stored-type');
    expect(t.takeException(), isNull);
  });
  testWidgets('missing category is not represented as a clickable live card', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        StorefrontCards(
          settings: StorefrontSettings.parse({
            'motion': false,
            'cards': [card(category: 'missing')],
          }, local: false),
          companyName: '',
          categories: const [],
          onCategory: (_) => fail('missing'),
        ),
      ),
    );
    expect(find.text('نوع منتجات محفوظ'), findsNothing);
  });
  for (final width in [320.0, 390.0, 800.0]) {
    testWidgets('RTL cards at $width and large text fit without overflow', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        host(
          Padding(
            padding: const EdgeInsets.all(16),
            child: StorefrontCards(
              settings: StorefrontSettings.parse({
                'title': 'جمالك يبدأ من اختيارك',
                'subtitle': 'عبارة الشركة القابلة للتعديل',
                'announcement': 'إعلان حقيقي من إعدادات الشركة',
                'motion': false,
                'cards': [card()],
              }, local: false),
              companyName: 'هوية الشركة',
              categories: const [category],
              onCategory: (_) {},
            ),
          ),
          scale: 1.5,
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('reduced motion exposes one static announcement', (t) async {
    await t.pumpWidget(
      host(
        const StorefrontAnnouncement(
          text: 'عبارة الشركة',
          color: Colors.white,
          motion: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('عبارة الشركة'), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('announcement can pause moving presentation', (t) async {
    await t.pumpWidget(
      host(
        const StorefrontAnnouncement(
          text: 'إعلان',
          color: Colors.blue,
          motion: true,
        ),
        reduced: false,
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.byIcon(Icons.pause));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('editor never returns an invalid empty title', (t) async {
    await t.pumpWidget(
      host(
        StorefrontCardEditor(
          categories: const [category],
          allowLocal: true,
          isCurrent: () => true,
        ),
      ),
    );
    await t.tap(find.text('اعتماد البطاقة في المسودة'));
    await t.pump();
    expect(find.text('أدخل عنوانًا'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  test('new admin path remains company-permission guarded', () {
    const user = SessionUser(id: 'inert', email: '', companyRoles: {});
    expect(
      PermissionPolicy.screen(user, '/admin/storefront', companyId: 'c'),
      false,
    );
    expect(
      PermissionPolicy.screen(null, '/admin/storefront', companyId: 'c'),
      false,
    );
  });
}
