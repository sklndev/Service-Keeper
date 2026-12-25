import 'package:flutter/material.dart';

/// A menu entry with its icon.
PopupMenuItem<String> iconMenuItem(String value, IconData icon, String label) =>
    PopupMenuItem(
      value: value,
      child: Row(children: [
        Icon(icon, size: 20),
        const SizedBox(width: 14),
        Flexible(child: Text(label)),
      ]),
    );
