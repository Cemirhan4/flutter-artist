import 'package:artist_studio/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Studio shows all required input controls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const StudioApp());
    await tester.pumpAndSettle();
    expect(find.text('Digi Studio'), findsOneWidget);
    expect(find.text('Paint'), findsOneWidget);
    expect(find.text('Colorize'), findsOneWidget);
    expect(find.text('Resolution'), findsOneWidget);
    expect(find.byTooltip('Voice input'), findsOneWidget);
    expect(find.byTooltip('Send message'), findsOneWidget);
  });
}
