import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/main.dart';

void main() {
  testWidgets('Smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const KaraApp());
    expect(find.byType(KaraApp), findsOneWidget);
  });
}
