import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import 'detail_common.dart';

/// Soil Health: left empty until its model is added.
class SoilHealthScreen extends StatelessWidget {
  const SoilHealthScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) {
    final words = context.tr('soil_health').split(' ');
    return ComingSoonScreen(title1: words.first, title2: words.skip(1).join(' '), icon: Icons.layers_outlined);
  }
}
