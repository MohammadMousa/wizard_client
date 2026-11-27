package com.wizard.client

import io.flutter.embedding.android.FlutterActivity

// wizard_client has no kiosk hardware (no payment terminal, no USB serial, no
// diagnostics/trace-log pipeline) — plain FlutterActivity, nothing native to
// wire up.
class MainActivity : FlutterActivity()
