import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carrito_el_torreon/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ListaPreciosApp()),
    );

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
