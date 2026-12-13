import 'package:flutter/material.dart';

import '../domain/assistant_intent.dart';

enum AssistantExpression { idle, speaking, thinking, alert, success }

/// Bundled Material glyphs, not generated/downloaded portraits. No voice,
/// presence or business-success claim is inferred from a decorative state.
class AssistantAvatar extends StatelessWidget {
  const AssistantAvatar({
    this.persona = AssistantPersona.customerService,
    this.expression = AssistantExpression.idle,
    this.size = 36,
    super.key,
  });
  final AssistantPersona persona;
  final AssistantExpression expression;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final friendly = persona == AssistantPersona.customerService;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final colors = switch (persona) {
      AssistantPersona.customerService => [
        const Color(0xffa03575),
        const Color(0xff6c416f),
      ],
      AssistantPersona.sales => [
        const Color(0xff16466b),
        const Color(0xff227a81),
      ],
      AssistantPersona.personal => [
        const Color(0xff514388),
        const Color(0xff32628c),
      ],
      AssistantPersona.merchant => [
        const Color(0xff6c561e),
        const Color(0xff16466b),
      ],
    };
    final badge = switch (persona) {
      AssistantPersona.customerService => Icons.local_florist_rounded,
      AssistantPersona.sales => Icons.shopping_bag_outlined,
      AssistantPersona.personal => Icons.auto_awesome,
      AssistantPersona.merchant => Icons.storefront_outlined,
    };
    final stateIcon = switch (expression) {
      AssistantExpression.idle => null,
      AssistantExpression.speaking => Icons.chat_bubble_outline,
      AssistantExpression.thinking => Icons.more_horiz,
      AssistantExpression.alert => Icons.priority_high,
      AssistantExpression.success => Icons.check,
    };
    final stateLabel = switch (expression) {
      AssistantExpression.idle => ar ? 'جاهز' : 'Ready',
      AssistantExpression.speaking =>
        ar ? 'يعرض إجابة نصية' : 'Presenting a text answer',
      AssistantExpression.thinking => ar ? 'يقرأ المصادر' : 'Reading sources',
      AssistantExpression.alert => ar ? 'تنبيه' : 'Attention',
      AssistantExpression.success =>
        ar ? 'اكتملت قراءة المصدر' : 'Source reading completed',
    };
    final personaLabel = ar
        ? (friendly ? 'روبوتة خدمة العملاء' : assistantPersonaLabel(persona))
        : switch (persona) {
            AssistantPersona.customerService => 'Customer service assistant',
            AssistantPersona.sales => 'Sales assistant',
            AssistantPersona.personal => 'Personal assistant',
            AssistantPersona.merchant => 'Merchant assistant',
          };
    return Semantics(
      label: '$personaLabel — $stateLabel',
      image: true,
      child: ExcludeSemantics(
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: reduced ? 0 : 180),
          child: Container(
            key: ValueKey('${persona.name}:${expression.name}'),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: colors),
              // B10: حلقة بيضاء رفيعة وظل أوضح — أيقونة عائمة أوضح على
              // كل الخلفيات دون تغيير معنى الحالة أو الشخصية.
              border: Border.all(color: Colors.white, width: size * .055),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33174d7b),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  // B10: رمز موحد ممتلئ بدل تفاوض الحالتين
                  Icons.smart_toy_rounded,
                  color: Colors.white,
                  size: size * .64,
                ),
                PositionedDirectional(
                  end: 0,
                  top: 0,
                  child: Icon(
                    badge,
                    size: size * .30,
                    color: const Color(0xffffdfb0),
                  ),
                ),
                if (stateIcon != null)
                  PositionedDirectional(
                    start: 0,
                    bottom: 0,
                    child: Container(
                      width: size * .36,
                      height: size * .36,
                      decoration: BoxDecoration(
                        color: expression == AssistantExpression.alert
                            ? const Color(0xffb3261e)
                            : const Color(0xff16466b),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white),
                      ),
                      child: Icon(
                        stateIcon,
                        size: size * .25,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
