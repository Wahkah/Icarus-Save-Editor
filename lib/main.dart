import 'package:flutter/material.dart';

import 'services/game_save.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

void main() {
  runApp(const EditorApp());
}

class EditorApp extends StatelessWidget {
  const EditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Icarus Save Editor',
      debugShowCheckedModeBanner: false,
      theme: EditorTheme.light(),
      darkTheme: EditorTheme.dark(),
      themeMode: ThemeMode.dark,
      home: const _Loader(),
    );
  }
}

/// Loads the save before showing the editor.
///
/// Reading a world save means inflating and parsing several megabytes, so it
/// happens once at startup behind a progress indicator rather than lazily per
/// screen.
class _Loader extends StatefulWidget {
  const _Loader();

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<GameSave> _future;

  @override
  void initState() {
    super.initState();
    _future = GameSave.load();
  }

  void _retry() => setState(() => _future = GameSave.load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameSave>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Message(
            icon: Icons.hourglass_empty,
            title: 'Reading your saves',
            message: 'World saves are a few megabytes of compressed data, so '
                'this takes a moment.',
            busy: true,
          );
        }

        final error = snapshot.error;
        if (error != null) {
          return _Message(
            icon: Icons.error_outline,
            title: 'Could not open your saves',
            message: '$error',
            onRetry: _retry,
          );
        }

        return EditorShell(save: snapshot.data!);
      },
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool busy;
  final VoidCallback? onRetry;

  const _Message({
    required this.icon,
    required this.title,
    required this.message,
    this.busy = false,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(EditorTheme.gapLg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const CircularProgressIndicator()
                else
                  Icon(icon, size: 44, color: theme.colorScheme.error),
                const SizedBox(height: EditorTheme.gapLg),
                Text(title,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center),
                const SizedBox(height: EditorTheme.gapSm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: EditorTheme.gapLg),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
