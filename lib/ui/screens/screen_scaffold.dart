import 'package:flutter/material.dart';

import '../theme.dart';

/// Common frame for every screen: a title block, optional actions and search, and
/// the body below.
///
/// Having one of these keeps headers, spacing and search behaviour identical
/// across screens rather than hand-built each time.
class ScreenScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;

  /// Shows a search field when given.
  final ValueChanged<String>? onSearch;
  final String searchHint;

  /// Shown between the header and the body, for warnings.
  final Widget? banner;

  const ScreenScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.onSearch,
    this.searchHint = 'Search',
    this.banner,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(EditorTheme.gapLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.headlineSmall),
                    if (subtitle != null) ...[
                      const SizedBox(height: EditorTheme.gapXs),
                      Text(subtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              ...actions,
            ],
          ),
          if (onSearch != null) ...[
            const SizedBox(height: EditorTheme.gapMd),
            TextField(
              decoration: InputDecoration(
                hintText: searchHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: onSearch,
            ),
          ],
          if (banner != null) ...[
            const SizedBox(height: EditorTheme.gapMd),
            banner!,
          ],
          const SizedBox(height: EditorTheme.gapMd),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Placeholder for a screen or list with nothing to show.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 44, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: EditorTheme.gapMd),
            Text(title,
                style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: EditorTheme.gapSm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline warning, for things the user should know before editing.
class WarningBanner extends StatelessWidget {
  final String message;
  final IconData icon;

  const WarningBanner(
      {super.key, required this.message, this.icon = Icons.warning_amber});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(EditorTheme.gapMd),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: EditorTheme.gapMd),
          Expanded(
            child: Text(message,
                style: TextStyle(color: theme.colorScheme.onErrorContainer)),
          ),
        ],
      ),
    );
  }
}
