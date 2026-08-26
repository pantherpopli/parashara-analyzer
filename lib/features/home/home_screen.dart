import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../core/errors/unresolved.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _layers = <(String, String)>[
    ('Source data', 'Original supplied documents and typed input.'),
    ('Extracted data', 'Untrusted candidates from documents.'),
    ('Verified data', 'Accepted after review. Nothing is verified yet.'),
    ('Calculated data', 'Deterministic engine output only.'),
    ('Rule-based findings', 'Versioned rules applied to verified facts.'),
    ('Traditional remedies', 'Linked to approved rules only.'),
    ('AI explanations', 'Prose over verified findings only.'),
  ];

  @override
  Widget build(BuildContext context) {
    return PlaceholderBody(
      title: AppStrings.appName,
      summary: AppStrings.appTagline,
      banner: const NotImplementedBanner(
        message: AppStrings.calculationEngineNotImplemented,
      ),
      children: [
        Text(
          AppStrings.noFakeData,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        for (final layer in _layers)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(layer.$1),
              subtitle: Text(layer.$2),
              trailing: Text(
                UnresolvedReason.notImplemented.label,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ),
      ],
    );
  }
}
