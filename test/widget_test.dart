import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:biyahe_log/screens/login_screen.dart';

void main() {
  testWidgets('login screen renders for a fresh install', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onAuthenticated: (_) {},
        ),
      ),
    );

    expect(find.text('BiyaheLog'), findsOneWidget);
    expect(find.text('Sign In').at(0), findsOneWidget); // Title
    expect(find.text('Cloud sync enabled'), findsOneWidget);
    expect(find.text('New here? Create an account'), findsOneWidget);
  });

  testWidgets('login form validates empty fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onAuthenticated: (_) {},
        ),
      ),
    );

    // Tap the button (second "Sign In" text)
    await tester.tap(find.text('Sign In').last);
    await tester.pump();

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });
}
