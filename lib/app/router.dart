import 'package:flutter/material.dart';

import '../core/constants/app_strings.dart';
import '../features/analysis/analysis_screen.dart';
import '../features/chart/kundali_screen.dart';
import '../features/home/home_screen.dart';
import '../features/ingest/import_report_screen.dart';
import '../features/ingest/verification_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/settings/settings_screen.dart';

enum AppDestination {
  dashboard,
  importReport,
  verification,
  kundali,
  analysis,
  reports,
  settings,
}

class AppDestinationInfo {
  const AppDestinationInfo({
    required this.destination,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final AppDestination destination;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

class AppRouter {
  AppRouter._();

  static final List<AppDestinationInfo> destinations = [
    AppDestinationInfo(
      destination: AppDestination.dashboard,
      label: AppStrings.dashboard,
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      builder: (_) => const HomeScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.importReport,
      label: AppStrings.importReport,
      icon: Icons.upload_file_outlined,
      selectedIcon: Icons.upload_file,
      builder: (_) => const ImportReportScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.verification,
      label: AppStrings.verification,
      icon: Icons.verified_outlined,
      selectedIcon: Icons.verified,
      builder: (_) => const VerificationScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.kundali,
      label: AppStrings.kundali,
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome,
      builder: (_) => const KundaliScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.analysis,
      label: AppStrings.analysis,
      icon: Icons.analytics_outlined,
      selectedIcon: Icons.analytics,
      builder: (_) => const AnalysisScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.reports,
      label: AppStrings.reports,
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      builder: (_) => const ReportsScreen(),
    ),
    AppDestinationInfo(
      destination: AppDestination.settings,
      label: AppStrings.settings,
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      builder: (_) => const SettingsScreen(),
    ),
  ];
}
