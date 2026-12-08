import 'package:flutter/material.dart';

const Color navy = Color(0xFF172554);
const Color blue = Color(0xFF2563EB);
const Color muted = Color(0xFF64748B);
const Color red = Color(0xFFDC2626);
const Color amber = Color(0xFFD97706);
const Color green = Color(0xFF059669);
const Color purple = Color(0xFF7C3AED);

Color severityColor(String severity) {
  switch (severity) {
    case 'CRITICAL':
      return const Color(0xFF991B1B);
    case 'HIGH':
      return red;
    case 'MEDIUM':
      return amber;
    case 'LOW':
      return green;
    default:
      return blue;
  }
}

Color riskLevelColor(String level) {
  switch (level) {
    case 'CRITICAL':
      return const Color(0xFF991B1B);
    case 'HIGH':
      return red;
    case 'MEDIUM':
      return amber;
    default:
      return green;
  }
}