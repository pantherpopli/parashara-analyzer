import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class VerificationScreen extends StatelessWidget {
  const VerificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.verification,
      summary: 'Extracted fields will be reviewed here. Extracted values will never be trusted automatically.',
      banner: NotImplementedBanner(
        message: AppStrings.verificationNotImplemented,
      ),
      children: [
        Text(
          'If a source document and a later calculation disagree, both values will be kept and the discrepancy will be recorded. No fields are shown because none have been extracted.',
        ),
      ],
    );
  }
}
