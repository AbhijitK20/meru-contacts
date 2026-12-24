import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meru_contacts/main.dart';

void main() {
  testWidgets('Contacts list smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MeruContactsApp());
    expect(find.text('Contacts'), findsOneWidget);
  });
}
