import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.reports,
      summary: 'Visual reports will assemble verified source data, calculated results, findings, and optional explanations. None of those layers exist yet.',
      banner: NotImplementedBanner(
        message: AppStrings.reportGenerationNotImplemented,
      ),
      children: [Text(AppStrings.noFakeData)],
    );
  }
}
