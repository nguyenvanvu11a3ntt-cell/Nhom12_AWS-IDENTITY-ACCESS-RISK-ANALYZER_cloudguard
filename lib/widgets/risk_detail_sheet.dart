import 'package:material_ui/material_ui.dart';

import '../models/scan_history_models.dart';
import 'backend_state_widgets.dart';

Future<void> openRiskDetailSheet(
  BuildContext context, {
  required ScanFinding finding,
}) => showFindingDetails(context, finding);
