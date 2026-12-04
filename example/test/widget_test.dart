import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk_example/main.dart';

void main() {
  testWidgets('demo page renders', (WidgetTester tester) async {
    await tester.pumpWidget(const DemoApp());
    expect(find.textContaining('FlyNarwhal SDK Demo'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
  });
}
