import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.analysis,
      summary: 'Rule-based analysis and Vimshottari Dasha require verified input and a deterministic calculation engine.',
      banner: NotImplementedBanner(
        message: AppStrings.calculationEngineNotImplemented,
      ),
      children: [Text(AppStrings.noFakeData)],
    );
  }
}
