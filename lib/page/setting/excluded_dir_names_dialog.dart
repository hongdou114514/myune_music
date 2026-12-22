import 'package:material_ui/material_ui.dart';

class ExcludedDirNamesDialog extends StatefulWidget {
  final List<String> initialNames;

  const ExcludedDirNamesDialog({super.key, required this.initialNames});

  @override
  State<ExcludedDirNamesDialog> createState() => _ExcludedDirNamesDialogState();
}

class _ExcludedDirNamesDialogState extends State<ExcludedDirNamesDialog> {
  late List<String> _names;
  final _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _names = List<String>.from(widget.initialNames);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _addName() {
    final raw = _textController.text.trim();
    if (raw.isEmpty) return;
    final lower = raw.toLowerCase();
    // 去重：已存在同名（忽略大小写）则不添加
    if (_names.any((n) => n.toLowerCase() == lower)) {
      _textController.clear();
      return;
    }
    setState(() {
      _names.add(raw);
      _textController.clear();
    });
  }

  void _removeName(String name) {
    setState(() => _names.remove(name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('排除目录名'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '按目录名匹配，不限层级，不区分大小写。\n'
                '例如填入 "低质量"，则任何路径中含名为"低质量"目录的文件都会被跳过。\n'
                '歌单根目录本身不参与匹配。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    decoration: const InputDecoration(
                      hintText: '输入目录名',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addName(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: _addName,
                  tooltip: '添加',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ..._names.map(
                  (name) => InputChip(
                    label: Text(name),
                    onDeleted: () => _removeName(name),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_names),
          child: const Text('确定'),
        ),
      ],
    );
  }
}
