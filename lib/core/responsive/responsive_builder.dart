import 'package:flutter/widgets.dart';

import 'layout_size.dart';

class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, LayoutSize size) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return builder(context, layoutSizeForWidth(constraints.maxWidth));
      },
    );
  }
}
