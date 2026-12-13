import 'dart:convert';

import 'assistant_intent.dart';

/// Device-local UI settings ONLY, never chat memory, identity or permissions.
class AssistantAppearance {
  const AssistantAppearance({
    this.x = 1,
    this.y = 1,
    this.minimized = false,
    this.persona = AssistantPersona.customerService,
  });
  final double x, y;
  final bool minimized;
  final AssistantPersona persona;

  AssistantAppearance copyWith({
    double? x,
    double? y,
    bool? minimized,
    AssistantPersona? persona,
  }) => AssistantAppearance(
    x: x ?? this.x,
    y: y ?? this.y,
    minimized: minimized ?? this.minimized,
    persona: persona ?? this.persona,
  );

  String encode() => jsonEncode({
    'schema': 1,
    'x': x,
    'y': y,
    'minimized': minimized,
    'persona': persona.name,
  });

  static AssistantAppearance decode(String? value) {
    if (value == null) return const AssistantAppearance();
    try {
      if (value.length > 512) return const AssistantAppearance();
      final json = jsonDecode(value);
      if (json is! Map ||
          json['schema'] != 1 ||
          json['x'] is! num ||
          json['y'] is! num ||
          json['minimized'] is! bool) {
        return const AssistantAppearance();
      }
      final x = (json['x'] as num).toDouble();
      final y = (json['y'] as num).toDouble();
      final personas = AssistantPersona.values.where(
        (p) => p.name == json['persona'],
      );
      if (!x.isFinite ||
          !y.isFinite ||
          x < 0 ||
          x > 1 ||
          y < 0 ||
          y > 1 ||
          personas.length != 1) {
        return const AssistantAppearance();
      }
      return AssistantAppearance(
        x: x,
        y: y,
        minimized: json['minimized'] as bool,
        persona: personas.single,
      );
    } on FormatException {
      return const AssistantAppearance();
    }
  }
}
