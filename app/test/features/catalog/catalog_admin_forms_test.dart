import 'package:app/features/search/search_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/catalog/catalog_admin_forms.dart';
import 'package:app/features/catalog/catalog_image_panel.dart';
import 'package:app/features/catalog/catalog_product_variants.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FormCompany extends SelectedCompanyController {
  @override
  String? build() => null;
}

Widget _formScope(Widget child) => ProviderScope(
  overrides: [
    selectedCompanyProvider.overrideWith(_FormCompany.new),
    localSearchProvider.overrideWith(
      (ref) async => throw StateError('no session in metadata-only fixture'),
    ),
  ],
  child: child,
);
void main() {
  testWidgets(
    'edit form exposes metadata save without implying variant or price edits',
    (tester) async {
      final slug = TextEditingController();
      final nameAr = TextEditingController();
      final nameEn = TextEditingController();
      final description = TextEditingController();
      final sku = TextEditingController();
      final variants = [CatalogVariantDraft()];
      addTearDown(() {
        for (final controller in [slug, nameAr, nameEn, description, sku]) {
          controller.dispose();
        }
        for (final variant in variants) {
          variant.dispose();
        }
      });

      await tester.pumpWidget(
        _formScope(
          MaterialApp(
            locale: const Locale('en'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: CatalogProductForm(
                  formKey: GlobalKey<FormState>(),
                  categories: const AsyncData([
                    CatalogCategory(
                      id: 'category-1',
                      slug: 'care',
                      nameAr: 'العناية',
                      nameEn: 'Care',
                    ),
                  ]),
                  selectedCategoryId: 'category-1',
                  onCategoryChanged: (_) {},
                  onRetryCategories: () {},
                  slug: slug,
                  nameAr: nameAr,
                  nameEn: nameEn,
                  description: description,
                  sku: sku,
                  variants: variants,
                  minorUnit: 2,
                  onAddVariant: () {},
                  onRemoveVariant: (_) {},
                  currency: 'JOD',
                  busy: false,
                  editing: true,
                  submitLabel: 'Save changes',
                  onSubmit: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Save changes'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(5));
      expect(find.textContaining('Variant name'), findsNothing);
      expect(find.textContaining('Unit price'), findsNothing);
    },
  );

  testWidgets('new product form keeps variant and price inputs available', (
    tester,
  ) async {
    final controllers = List.generate(5, (_) => TextEditingController());
    final variants = [CatalogVariantDraft()];
    addTearDown(() {
      for (final controller in controllers) {
        controller.dispose();
      }
      for (final variant in variants) {
        variant.dispose();
      }
    });

    await tester.pumpWidget(
      _formScope(
        MaterialApp(
          locale: const Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CatalogProductForm(
                formKey: GlobalKey<FormState>(),
                categories: const AsyncData([
                  CatalogCategory(
                    id: 'category-1',
                    slug: 'care',
                    nameAr: 'العناية',
                    nameEn: 'Care',
                  ),
                ]),
                selectedCategoryId: 'category-1',
                onCategoryChanged: (_) {},
                onRetryCategories: () {},
                slug: controllers[0],
                nameAr: controllers[1],
                nameEn: controllers[2],
                description: controllers[3],
                sku: controllers[4],
                variants: variants,
                minorUnit: 2,
                onAddVariant: () {},
                onRemoveVariant: (_) {},
                currency: 'JOD',
                busy: false,
                editing: false,
                submitLabel: 'Create product',
                onSubmit: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(TextFormField), findsNWidgets(12));
  });

  test('variant payload converts each price to exact minor units', () {
    final first = CatalogVariantDraft(
      sku: 'sku-1',
      name: 'Small',
      price: '3.5',
    );
    final second = CatalogVariantDraft(
      sku: 'sku-2',
      name: 'Large',
      price: '12.34',
    );
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    expect(catalogVariantsPayload([first, second], 2), [
      {'sku': 'sku-1', 'name': 'Small', 'itemKind': 'stock', 'priceMinor': 350},
      {
        'sku': 'sku-2',
        'name': 'Large',
        'itemKind': 'stock',
        'priceMinor': 1234,
      },
    ]);
    expect(catalogAmountToMinor('3.51', 0), isNull);
    expect(catalogAmountToMinor('3.501', 2), isNull);
  });

  test('variant payload leaves an unspecified price absent', () {
    final variant = CatalogVariantDraft(sku: 'sku-empty', name: 'Unpriced');
    addTearDown(variant.dispose);

    expect(catalogVariantsPayload([variant], 2), [
      {'sku': 'sku-empty', 'name': 'Unpriced', 'itemKind': 'stock'},
    ]);
  });

  testWidgets('catalog admin previews embedded images without cropping', (
    tester,
  ) async {
    await tester.pumpWidget(
      _formScope(
        const MaterialApp(
          home: Scaffold(
            body: CatalogAdminImagePreview(
              url: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAX+XDSwAAAABJRU5ErkJggg==',
            ),
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    final resized = image.image as ResizeImage;
    expect(resized.imageProvider, isA<MemoryImage>());
    expect(resized.width, 720);
    expect(resized.height, 720);
    expect(image.fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'variant editor allows adding rows but prevents removing the last',
    (tester) async {
      final variants = [CatalogVariantDraft()];
      addTearDown(() {
        for (final variant in variants) {
          variant.dispose();
        }
      });
      await tester.pumpWidget(
        _formScope(
          MaterialApp(
            locale: const Locale('en'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => Form(
                    child: CatalogVariantsEditor(
                      variants: variants,
                      currency: 'JOD',
                      minorUnit: 3,
                      onAdd: () =>
                          setState(() => variants.add(CatalogVariantDraft())),
                      onRemove: (index) => setState(() {
                        variants.removeAt(index).dispose();
                      }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final removeButton = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.delete_outline),
          matching: find.byType(IconButton),
        ),
      );
      expect(removeButton.onPressed, isNull);
      await tester.tap(find.text('Add variant'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(14));
      final deleteButtons = find.ancestor(
        of: find.byIcon(Icons.delete_outline),
        matching: find.byType(IconButton),
      );
      expect(tester.widgetList<IconButton>(deleteButtons).length, 2);
      expect(
        tester
            .widgetList<IconButton>(deleteButtons)
            .every((button) => button.onPressed != null),
        isTrue,
      );
      await tester.tap(deleteButtons.last);
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(7));
    },
  );

  test('product image metadata keeps the semantic alternative text', () {
    final product = StoreProduct.fromJson({
      'id': 'p-1',
      'slug': 'serum',
      'sku': 'SERUM-1',
      'name_ar': 'سيروم',
      'name_en': 'Serum',
      'currency': 'JOD',
      'image_url': 'https://cdn.example.test/serum.webp',
      'image_alt_text': 'Hydrating serum bottle',
    });

    expect(product.imageUrl, 'https://cdn.example.test/serum.webp');
    expect(product.imageAlt, 'Hydrating serum bottle');
  });
}
