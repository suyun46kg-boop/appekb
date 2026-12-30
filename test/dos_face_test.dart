import 'package:ekbkyrgyzdar/components/dos_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host({bool thinking = false, bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Center(child: DosFace(size: 40, thinking: thinking)),
        ),
      );

  testWidgets('idle → thinking → answer, then no leaked timers',
      (tester) async {
    await tester.pumpWidget(host());
    expect(tester.getSize(find.byType(DosFace)), const Size(40, 40));

    await tester.pumpWidget(host(thinking: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);

    // Сценки в покое.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('stays still when animations are disabled', (tester) async {
    await tester.pumpWidget(host(still: true));
    await tester.pumpWidget(host(still: true, thinking: true));
    await tester.pump(const Duration(seconds: 10));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('shimmer runs, and stops when disabled or turned off',
      (tester) async {
    Widget face({bool still = false, bool shimmer = true}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Center(child: DosFace(size: 42, shimmer: shimmer)),
          ),
        );
    await tester.pumpWidget(face());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(face(still: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(face());
    await tester.pumpWidget(face(shimmer: false));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
