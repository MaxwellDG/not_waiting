import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/call_config.dart';

class InfoFieldEditor extends StatefulWidget {
  const InfoFieldEditor({super.key});

  @override
  State<InfoFieldEditor> createState() => _InfoFieldEditorState();
}

class _InfoFieldEditorState extends State<InfoFieldEditor> {
  final List<TextEditingController> _keyControllers = [];
  final List<TextEditingController> _valueControllers = [];

  @override
  void initState() {
    super.initState();
    final config = context.read<CallConfig>();
    _syncControllers(config.infoFields);
  }

  void _syncControllers(List<InfoField> fields) {
    // Update text on existing controllers if the model changed underneath them
    // (e.g. a saved task was loaded). Safe during typing because onChanged keeps
    // the model and controller in sync, so the texts will already match.
    for (int i = 0; i < _keyControllers.length && i < fields.length; i++) {
      if (_keyControllers[i].text != fields[i].key) {
        _keyControllers[i].text = fields[i].key;
      }
      if (_valueControllers[i].text != fields[i].value) {
        _valueControllers[i].text = fields[i].value;
      }
    }
    // Add controllers for any new fields
    while (_keyControllers.length < fields.length) {
      final i = _keyControllers.length;
      _keyControllers.add(TextEditingController(text: fields[i].key));
      _valueControllers.add(TextEditingController(text: fields[i].value));
    }
    // Remove controllers for deleted fields
    while (_keyControllers.length > fields.length) {
      _keyControllers.removeLast().dispose();
      _valueControllers.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    for (final c in _keyControllers) c.dispose();
    for (final c in _valueControllers) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CallConfig>(
      builder: (context, config, _) {
        _syncControllers(config.infoFields);
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your information',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'Provided when asked',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.45),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...List.generate(config.infoFields.length, (i) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 4,
                      child: TextField(
                        controller: _keyControllers[i],
                        onChanged: (v) => config.updateFieldKey(i, v),
                        style: const TextStyle(fontSize: 14),
                        decoration: const InputDecoration(
                          hintText: 'Field name',
                          isDense: true,
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: TextField(
                        controller: _valueControllers[i],
                        onChanged: (v) => config.updateFieldValue(i, v),
                        style: const TextStyle(fontSize: 14),
                        decoration: const InputDecoration(
                          hintText: 'Value',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedOpacity(
                      opacity: config.infoFields.length > 1 ? 1.0 : 0.2,
                      duration: const Duration(milliseconds: 150),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.remove_circle_outline_rounded,
                            size: 20,
                            color: isDark
                                ? const Color(0xFF8892A4)
                                : const Color(0xFFADB5C2),
                          ),
                          onPressed: config.infoFields.length > 1
                              ? () => config.removeInfoField(i)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: config.addInfoField,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
              label: const Text(
                'Add field',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        );
      },
    );
  }
}
