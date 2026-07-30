import 'package:flutter/material.dart';

import '../theme.dart';

/// A searchable list to pick one thing from.
///
/// The game tables are large — 3,073 items, 2,645 stats, 731 buffs — so every
/// picker needs the same search-and-scroll treatment. One generic dialog serves
/// them all rather than four that drift apart.
Future<T?> showPicker<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required String Function(T option) label,
  required String Function(T option) detail,
  required bool Function(T option, String query) matches,
  String searchHint = 'Search',
  String? note,
  Widget Function(T option)? badge,
}) {
  return showDialog<T>(
    context: context,
    builder: (context) => _PickerDialog<T>(
      title: title,
      options: options,
      label: label,
      detail: detail,
      matches: matches,
      searchHint: searchHint,
      note: note,
      badge: badge,
    ),
  );
}

class _PickerDialog<T> extends StatefulWidget {
  final String title;
  final List<T> options;
  final String Function(T) label;
  final String Function(T) detail;
  final bool Function(T, String) matches;
  final String searchHint;
  final String? note;
  final Widget Function(T)? badge;

  const _PickerDialog({
    required this.title,
    required this.options,
    required this.label,
    required this.detail,
    required this.matches,
    required this.searchHint,
    this.note,
    this.badge,
  });

  @override
  State<_PickerDialog<T>> createState() => _PickerDialogState<T>();
}

class _PickerDialogState<T> extends State<_PickerDialog<T>> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<T> get _visible {
    if (_query.isEmpty) return widget.options;

    return widget.options
        .where((option) => widget.matches(option, _query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _visible;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(EditorTheme.gapLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: EditorTheme.gapMd),
              TextField(
                controller: _search,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: EditorTheme.gapSm),
              Text(
                '${visible.length} of ${widget.options.length}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: EditorTheme.gapSm),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Text('Nothing matches "$_query".',
                            style: theme.textTheme.bodyMedium),
                      )
                    : ListView.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final option = visible[index];
                          final detail = widget.detail(option);

                          return ListTile(
                            title: Text(widget.label(option)),
                            subtitle: detail.isEmpty
                                ? null
                                : Text(detail,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: codeStyle(context)),
                            trailing: widget.badge?.call(option),
                            onTap: () => Navigator.of(context).pop(option),
                          );
                        },
                      ),
              ),
              if (widget.note != null) ...[
                const SizedBox(height: EditorTheme.gapSm),
                Text(widget.note!, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: EditorTheme.gapSm),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
