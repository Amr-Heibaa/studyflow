import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/app/studyflow_app.dart';

void main() {
  testWidgets('foundation app renders the tagline', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: StudyFlowApp()));

    expect(find.text('Plan smarter. Study better.'), findsOneWidget);
  });
}
