import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import 'detail_common.dart';

/// Crop Recommendation: left empty until its model is added.
class CropScreen extends StatelessWidget {
  const CropScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) =>
      ComingSoonScreen(title1: context.tr('crop_title1'), title2: context.tr('crop_title2'), icon: Icons.eco_outlined);
}
