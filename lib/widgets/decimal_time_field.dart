import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class DecimalTimeField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final bool readOnly;

  const DecimalTimeField({
    super.key,
    required this.label,
    required this.controller,
    this.readOnly = false,
  });

  @override
  State<DecimalTimeField> createState() => _DecimalTimeFieldState();
}

class _DecimalTimeFieldState extends State<DecimalTimeField> {
  // 1. Create a dedicated FocusNode
  late FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();

    // 2. Listen directly to this specific text box's cursor
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        _formatText();
      }
    });

    // 3. Format on load for the "Edit Flight" screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _formatText();
    });
  }

  void _formatText() {
    final text = widget.controller.text;
    if (text.isNotEmpty) {
      double? val = double.tryParse(text);
      if (val != null) {
        String formatted = val.toStringAsFixed(1);

        if (widget.controller.text != formatted) {
          // 4. The ULTIMATE brute-force UI update
          // This tells Flutter: "Wipe the current text, insert this new formatted text,
          // and move the blinking cursor to the very end of the word."
          widget.controller.value = TextEditingValue(
            text: formatted,
            selection: TextSelection.collapsed(offset: formatted.length),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      focusNode: _focusNode, // 5. Attached directly to the field!
      readOnly: widget.readOnly,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
      ],
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        filled: widget.readOnly,
        fillColor: widget.readOnly ? Colors.white10 : null,
      ),
    );
  }
}
