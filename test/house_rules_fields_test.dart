import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/widgets/house_rules_fields.dart';

void main() {
  testWidgets('house policies show defaults and emit changes', (tester) async {
    final formKey = GlobalKey<FormState>();
    HouseRules? latest;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: HouseRulesFields(
                initial: const HouseRules(),
                onChanged: (rules) => latest = rules,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('House policies'), findsOneWidget);
    expect(find.text('1 month'), findsNWidgets(2));
    expect(find.text('5th'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '250');
    expect(latest?.lateFee, 250);
    expect(latest?.dueDay, 5);
    expect(formKey.currentState!.validate(), isTrue);

    await tester.enterText(find.byType(TextFormField).first, '-5');
    expect(formKey.currentState!.validate(), isFalse);
  });
}
