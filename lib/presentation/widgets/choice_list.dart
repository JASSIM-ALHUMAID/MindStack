import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/choices.dart';
import '../../theme/app_theme.dart';
import 'content_text.dart';

/// Multiple-choice options labelled A to D. With [markCorrect], the correct
/// one is bold, in the accent colour and ticked.
class ChoiceList extends StatelessWidget {
  const ChoiceList({
    required this.choices,
    required this.correctIndex,
    this.markCorrect = true,
    this.style,
    super.key,
  });

  final List<String> choices;
  final int? correctIndex;
  final bool markCorrect;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < choices.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _choice(i, base, markCorrect && i == correctIndex),
          ),
      ],
    );
  }

  Widget _choice(int index, TextStyle base, bool correct) {
    final style = correct
        ? base.copyWith(
            color: AppColors.primaryInk,
            fontWeight: FontWeight.w600,
          )
        : base;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A minimum width, not a fixed one, so large text does not wrap the
        // letter onto two lines.
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 24),
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text('${choiceLetter(index)}.', style: style),
          ),
        ),
        Expanded(child: ContentText(choices[index], style: style)),
        if (correct)
          const Padding(
            padding: EdgeInsets.only(left: 8),
            child: Icon(
              LucideIcons.check,
              size: 16,
              color: AppColors.primaryInk,
              semanticLabel: 'Correct answer',
            ),
          ),
      ],
    );
  }
}
