import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stormcrowngame/main.dart';

void main() {
  testWidgets('App builds without exceptions', (WidgetTester tester) async {
    await tester.pumpWidget(const StormCrownApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
