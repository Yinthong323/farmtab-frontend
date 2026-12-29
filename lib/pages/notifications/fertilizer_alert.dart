// Alerts of the fertilizer pumps (sensor_type 'FERTILIZER'). They have a
// message instead of a reading and a threshold.

bool isFertilizerAlert(Map<String, dynamic> alert) =>
    alert['sensor_type'] == 'FERTILIZER';

String fertilizerAlertTitle(Map<String, dynamic> alert) =>
    switch (alert['alert_type']) {
      'REBOOT' => 'Fertilizer Pi restarted',
      'NO_RISE' => 'EC did not rise after a dose',
      'AUTO_OFF' => 'Auto fertilization switched off',
      'DAILY_CAP' => 'Daily fertilizer limit reached',
      'PUMP' => 'Fertilizer pump problem',
      _ => 'Fertilizer',
    };
