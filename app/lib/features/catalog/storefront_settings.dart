import 'dart:convert';

import '../../core/widgets/image_reference_field.dart';

/// Public presentation only. Never accepts HTML, external actions or prices.
class StorefrontCard {
  const StorefrontCard({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.categoryId = '',
    this.image = '',
  });
  final String id, title, subtitle, categoryId, image;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'categoryId': categoryId,
    'image': image,
  };
}

class StorefrontSettings {
  const StorefrontSettings({
    this.title = '',
    this.subtitle = '',
    this.announcement = '',
    this.primary = '#194C70',
    this.accent = '#E3BD44',
    this.motion = true,
    this.cards = const [],
    this.loginImages = const [],
  });
  final String title, subtitle, announcement, primary, accent;
  final bool motion;
  final List<StorefrontCard> cards;
  final List<String> loginImages;
  static String text(dynamic value, int max) {
    if (value is! String ||
        value.length > max ||
        RegExp(r'[\x00-\x08\x0B-\x1F\x7F\u202A-\u202E\u2066-\u2069]')
            .hasMatch(value)) {
      throw const FormatException('storefront_text_invalid');
    }
    return value.trim();
  }

  static String image(dynamic value, bool local) {
    final v = text(value, local ? 5700000 : 2048);
    if (validateImageReference(v, allowLocal: local) != null) {
      throw const FormatException('storefront_image_invalid');
    }
    if (!v.startsWith('data:') && v.isNotEmpty) {
      final uri = Uri.parse(v);
      if (uri.hasQuery || uri.hasFragment) {
        throw const FormatException('storefront_image_private_link');
      }
    }
    return v;
  }

  factory StorefrontSettings.parse(dynamic value, {required bool local}) {
    if (value is! Map ||
        value.keys.any((k) => k is! String) ||
        value.keys.any(
          (k) => !const [
            'title',
            'subtitle',
            'announcement',
            'primary',
            'accent',
            'motion',
            'cards',
            'loginImages',
          ].contains(k),
        )) {
      throw const FormatException('storefront_settings_invalid');
    }
    String color(String name, String fallback) {
      final v = value[name] ?? fallback;
      if (v is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v)) {
        throw const FormatException('storefront_color_invalid');
      }
      return v.toUpperCase();
    }

    final rawCards = value['cards'] ?? const [];
    final rawImages = value['loginImages'] ?? const [];
    if (rawCards is! List ||
        rawCards.length > 12 ||
        rawImages is! List ||
        rawImages.length > 4 ||
        (value['motion'] != null && value['motion'] is! bool)) {
      throw const FormatException('storefront_limits_invalid');
    }
    final ids = <String>{};
    final cards = <StorefrontCard>[];
    for (final row in rawCards) {
      if (row is! Map ||
          row.keys.any(
            (k) => !const [
              'id',
              'title',
              'subtitle',
              'categoryId',
              'image',
            ].contains(k),
          )) {
        throw const FormatException('storefront_card_invalid');
      }
      final id = text(row['id'], 80), title = text(row['title'], 120);
      if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(id) ||
          !ids.add(id) ||
          title.isEmpty) {
        throw const FormatException('storefront_card_identity_invalid');
      }
      cards.add(
        StorefrontCard(
          id: id,
          title: title,
          subtitle: text(row['subtitle'] ?? '', 240),
          categoryId: text(row['categoryId'] ?? '', 80),
          image: image(row['image'] ?? '', local),
        ),
      );
    }
    final result = StorefrontSettings(
      title: text(value['title'] ?? '', 120),
      subtitle: text(value['subtitle'] ?? '', 240),
      announcement: text(value['announcement'] ?? '', 240),
      primary: color('primary', '#194C70'),
      accent: color('accent', '#E3BD44'),
      motion: value['motion'] ?? true,
      cards: List.unmodifiable(cards),
      loginImages: List.unmodifiable(rawImages.map((v) => image(v, local))),
    );
    if (utf8.encode(jsonEncode(result.toJson())).length >
        (local ? 6000000 : 50000)) {
      throw const FormatException('storefront_payload_too_large');
    }
    return result;
  }
  Map<String, dynamic> toJson() => {
    'title': title,
    'subtitle': subtitle,
    'announcement': announcement,
    'primary': primary,
    'accent': accent,
    'motion': motion,
    'cards': cards.map((c) => c.toJson()).toList(),
    'loginImages': loginImages,
  };
}

class StorefrontDocument {
  const StorefrontDocument(this.company, this.revision, this.settings);
  final String company;
  final int revision;
  final StorefrontSettings settings;
  factory StorefrontDocument.parse(
    dynamic row,
    String company, {
    required bool local,
  }) {
    if (row is! Map ||
        row['companyId'] != company ||
        row['revision'] is! int ||
        row['revision'] < 0 ||
        row['revision'] > 9007199254740991 ||
        [
          'pending',
          'local_pending',
          'requires_online_commit',
        ].any((k) => row[k] != null && row[k] != false && row[k] != 0)) {
      throw const FormatException('storefront_document_mismatch');
    }
    return StorefrontDocument(
      company,
      row['revision'],
      StorefrontSettings.parse(row['settings'], local: local),
    );
  }
  Map<String, dynamic> toJson() => {
    'companyId': company,
    'revision': revision,
    'settings': settings.toJson(),
  };
}
