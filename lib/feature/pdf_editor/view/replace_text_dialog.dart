import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ReplaceTextDialog extends StatefulWidget {
  const ReplaceTextDialog({super.key, required this.initialText});

  final String initialText;

  @override
  State<ReplaceTextDialog> createState() => _ReplaceTextDialogState();
}

class _ReplaceTextDialogState extends State<ReplaceTextDialog> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Replace selected word'),
        content: TextField(
          controller: _textController,
          autofocus: false,
          maxLines: 1,
          decoration: const InputDecoration(labelText: 'Replacement word'),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Get.back(result: _textController.text),
            child: const Text('Replace'),
          ),
        ],
      );
}
