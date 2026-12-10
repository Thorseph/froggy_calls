// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Shared color & icon semantics for detection verification statuses across
/// the Analysis Workspace sidebar and Library recording dropdowns.
///
/// - `confirmed`    -> Green
/// - `suggested`    -> Yellow
/// - `unknown_frog` -> Orange
/// - `rejected`     -> Red
Color detectionStatusColor(String labelStatus, {String? speciesUuid}) {
  if (labelStatus == 'rejected') return const Color(0xFFDC2626);
  if (labelStatus == 'unknown_frog' || speciesUuid == null) {
    return const Color(0xFFEA580C);
  }
  if (labelStatus == 'suggested') return const Color(0xFFCA8A04);
  if (labelStatus == 'confirmed') return const Color(0xFF15803D);
  return const Color(0xFF15803D);
}

IconData detectionStatusIcon(String labelStatus, {String? speciesUuid}) {
  if (labelStatus == 'rejected') return Icons.cancel_outlined;
  if (labelStatus == 'unknown_frog' || speciesUuid == null) {
    return Icons.help_outline;
  }
  if (labelStatus == 'suggested') return Icons.auto_awesome_outlined;
  return Icons.check_circle_outline;
}

String detectionStatusLabel(String labelStatus, {String? speciesUuid}) {
  if (labelStatus == 'rejected') return 'rejected';
  if (labelStatus == 'unknown_frog' || speciesUuid == null) {
    return 'unknown';
  }
  return labelStatus;
}
