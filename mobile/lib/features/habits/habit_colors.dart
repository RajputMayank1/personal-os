import 'package:flutter/material.dart';

const habitColorNames = ['rose', 'orange', 'amber', 'lime', 'green', 'teal', 'sky', 'blue', 'violet', 'pink'];

Color habitColor(String? name, Color fallback) => switch (name) {
      'rose' => const Color(0xFFF43F5E),
      'orange' => const Color(0xFFF97316),
      'amber' => const Color(0xFFF59E0B),
      'lime' => const Color(0xFF84CC16),
      'green' => const Color(0xFF22C55E),
      'teal' => const Color(0xFF14B8A6),
      'sky' => const Color(0xFF0EA5E9),
      'blue' => const Color(0xFF3B82F6),
      'violet' => const Color(0xFF8B5CF6),
      'pink' => const Color(0xFFEC4899),
      _ => fallback,
    };
