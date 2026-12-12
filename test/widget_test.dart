import 'package:flutter_test/flutter_test.dart';
import 'package:ims/main.dart';

void main() {
  testWidgets('StockMaster Pro App Smoke Test', (WidgetTester tester) async {
    await tester.pumpWidget(const StockMasterApp());
    expect(find.byType(StockMasterApp), findsOneWidget);
  });
}
