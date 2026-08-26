import 'package:flutter/material.dart';

class PlaceholderBody extends StatelessWidget {
  const PlaceholderBody({
    super.key,
    required this.title,
    required this.summary,
    this.banner,
    this.children = const [],
  });

  final String title;
  final String summary;
  final Widget? banner;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(summary, style: Theme.of(context).textTheme.bodyLarge),
            if (banner != null) ...[const SizedBox(height: 16), banner!],
            if (children.isNotEmpty) ...[
              const SizedBox(height: 24),
              ...children,
            ],
          ],
        ),
      ),
    );
  }
}
