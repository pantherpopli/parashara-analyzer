import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/placeholder_body.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.settings,
      summary: 'User preferences and local cache will live here. Authentication and methodology settings are not part of this shell.',
      children: [
        Text('No account, API, or calculation settings are available yet.'),
      ],
    );
  }
}
