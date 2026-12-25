import 'package:flutter/material.dart';

/// Text whose lines come out about equally long, so none ends on a lone word.
class BalancedText extends StatelessWidget {
  const BalancedText(this.text,
      {super.key, this.style, this.textAlign = TextAlign.start});

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final painter = TextPainter(
            text: TextSpan(
                text: text,
                style: DefaultTextStyle.of(context).style.merge(style)),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: box.maxWidth);
          final lines = painter.computeLineMetrics().length;
          if (lines < 2) {
            painter.dispose();
            return Text(text, style: style, textAlign: textAlign);
          }
          var narrow = 0.0;
          var wide = box.maxWidth;
          // The narrowest box that still takes no extra line.
          for (var i = 0; i < 8; i++) {
            final middle = (narrow + wide) / 2;
            painter.layout(maxWidth: middle);
            if (painter.computeLineMetrics().length > lines) {
              narrow = middle;
            } else {
              wide = middle;
            }
          }
          painter.dispose();
          return Align(
            alignment: textAlign == TextAlign.center
                ? Alignment.topCenter
                : AlignmentDirectional.topStart,
            heightFactor: 1,
            child: SizedBox(
              width: wide.ceilToDouble(),
              child: Text(text, style: style, textAlign: textAlign),
            ),
          );
        },
      );
}
