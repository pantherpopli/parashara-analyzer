import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../shared/widgets/not_implemented_banner.dart';
import '../../shared/widgets/placeholder_body.dart';

class ImportReportScreen extends StatelessWidget {
  const ImportReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(
      title: AppStrings.importReport,
      summary: 'Kundali PDFs, JHora reports, images, and structured input will be imported here in a later milestone.',
      banner: NotImplementedBanner(message: AppStrings.ingestionNotImplemented),
      children: [
        Text(
          'Source documents will be stored separately from extracted and verified data. Nothing is uploaded in this shell.',
        ),
      ],
    );
  }
}
