import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../look.dart';

/// Makes a colour from a hue or a hex code. [onPicked] tries it, [onSaved]
/// keeps it.
class ColourPicker extends StatefulWidget {
  const ColourPicker({
    super.key,
    required this.seed,
    required this.onPicked,
    required this.onSaved,
  });

  final int seed;
  final ValueChanged<int> onPicked, onSaved;

  @override
  State<ColourPicker> createState() => _ColourPickerState();
}

class _ColourPickerState extends State<ColourPicker> {
  late int _seed = widget.seed;
  late final _hex = TextEditingController(text: _code(_seed));

  static String _code(int seed) =>
      (seed & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  static Color _at(double hue) =>
      HSLColor.fromAHSL(1, hue, 0.7, 0.45).toColor();

  @override
  void didUpdateWidget(ColourPicker old) {
    super.didUpdateWidget(old);
    if (widget.seed != old.seed && widget.seed != _seed) {
      _seed = widget.seed;
      _hex.text = _code(_seed);
    }
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _typed(String text) {
    if (text.length != 6) return;
    setState(() => _seed = 0xFF000000 | int.parse(text, radix: 16));
    widget.onPicked(_seed);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            gradient: LinearGradient(
                colors: [for (var h = 0; h <= 360; h += 30) _at(h.toDouble())]),
          ),
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 28,
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              thumbColor: Colors.white,
              overlayColor: Colors.white24,
            ),
            child: Slider(
              value: HSLColor.fromColor(Color(_seed)).hue.clamp(0, 359),
              max: 359,
              semanticFormatterCallback: (_) => '#${_code(_seed)}',
              onChanged: (h) => setState(() {
                _seed = _at(h).toARGB32();
                _hex.text = _code(_seed);
              }),
              onChangeEnd: (_) {
                Haptics.tick();
                widget.onPicked(_seed);
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            CircleAvatar(radius: 18, backgroundColor: Color(_seed)),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _hex,
                maxLength: 6,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]'))
                ],
                decoration: InputDecoration(
                  prefixText: '#',
                  counterText: '',
                  isDense: true,
                  labelText: context.l10n.lookHex,
                  fillColor: cs.surface,
                ),
                onChanged: _typed,
              ),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(
              tooltip: context.l10n.lookKeepColour,
              onPressed: () {
                Haptics.tick();
                FocusScope.of(context).unfocus();
                widget.onSaved(_seed);
              },
              icon: const Icon(Icons.check),
            ),
          ],
        ),
      ],
    );
  }
}
