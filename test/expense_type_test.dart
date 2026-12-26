import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/shared/widgets/type_toggle.dart';

void main() {
  testWidgets('family expense type can be selected', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TypeToggle(
            selected: 'personal',
            onChanged: (value) {
              selected = value;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Family'));

    expect(selected, 'family');
  });
}
