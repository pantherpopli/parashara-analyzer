import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class KundaliScreen extends StatelessWidget {
  const KundaliScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.kundali,
      summary: 'Planetary positions, signs, houses, Nakshatra, Pada, and divisional charts will appear only after a deterministic engine is implemented and verified.',
      banner: NotImplementedBanner(
        message: AppStrings.calculationEngineNotImplemented,
      ),
      children: [Text(AppStrings.noFakeData)],
    );
  }
}
