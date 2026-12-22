import 'package:flutter_test/flutter_test.dart';
import 'package:wizard_client/widgets/connection_gate_overlay.dart';

void main() {
  test('three quick taps open the connection screen, slow ones do not', () {
    final t = QuickTaps();
    final start = DateTime(2026, 1, 1);
    expect(t.tap(start), isFalse);
    expect(t.tap(start.add(const Duration(milliseconds: 400))), isFalse);
    expect(t.tap(start.add(const Duration(milliseconds: 800))), isTrue);
    // A pause starts the count again.
    expect(t.tap(start.add(const Duration(seconds: 5))), isFalse);
    expect(t.tap(start.add(const Duration(seconds: 8))), isFalse);
    expect(t.tap(start.add(const Duration(seconds: 8, milliseconds: 300))),
        isFalse);
  });
}
