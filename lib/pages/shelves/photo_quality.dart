import 'package:flutter/material.dart';

import 'growth_style.dart';

// ─────────────────────────────────────────────────────────────
// Photo problems. The server marks every photo 'ok', 'dark' (the grow
// lights were off) or 'dim' (much darker than the cycle's other photos).
// The canopy number of a dark or dim photo (often 0) is not real, so the
// app shows "Photo problem" instead of the number.
// ─────────────────────────────────────────────────────────────

bool isPhotoProblem(dynamic quality) => quality == 'dark' || quality == 'dim';

String photoProblemText(dynamic quality) => quality == 'dark'
    ? 'Photo problem: lights were off'
    : 'Photo problem: light too dim';

/// Shown in place of the canopy numbers of a dark or dim photo.
Widget photoProblemNote(dynamic quality, {String? detail}) {
  return Row(
    children: [
      const Icon(
        Icons.lightbulb_outline_rounded,
        size: 18,
        color: GrowthColors.amber,
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              photoProblemText(quality),
              style: GrowthStyle.text(size: 13, weight: FontWeight.w700),
            ),
            if (detail != null) ...[
              const SizedBox(height: 2),
              Text(
                detail,
                style: GrowthStyle.text(
                  size: 11.5,
                  weight: FontWeight.w400,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// What a day's growth is compared with: the previous day, or an earlier
/// day when the days in between have no usable photo.
String growthComparedWith(dynamic day, dynamic fromDay) {
  if (day is num && fromDay is num && day - fromDay > 1) {
    return 'vs Day ${fromDay.toInt()}';
  }
  return 'vs previous day';
}

/// One entry of a chart legend: a short line (dashed or solid) and a label.
Widget chartLegendItem(String label, Color color, {bool dashed = false}) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (int i = 0; i < (dashed ? 3 : 1); i++)
        Container(
          width: dashed ? 5 : 20,
          height: 2.5,
          margin: EdgeInsets.only(right: dashed && i < 2 ? 2.5 : 0),
          color: color,
        ),
      const SizedBox(width: 6),
      Text(
        label,
        style: GrowthStyle.text(
          size: 11.5,
          weight: FontWeight.w500,
          color: GrowthColors.body,
        ),
      ),
    ],
  );
}
