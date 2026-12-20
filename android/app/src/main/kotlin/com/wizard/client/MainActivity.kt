package com.wizard.client

import io.flutter.embedding.android.FlutterFragmentActivity

// wizard_client has no kiosk hardware (no payment terminal, no USB serial, no
// diagnostics/trace-log pipeline) — nothing native to wire up. A fragment
// activity because the fingerprint prompt needs one.
class MainActivity : FlutterFragmentActivity()
