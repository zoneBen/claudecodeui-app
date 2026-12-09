import 'package:cloudcli_mobile/widgets/brand_mark.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('brand mark renders the terminal glyph', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: BrandMark(size: 48))),
      ),
    );

    expect(find.text('>_'), findsOneWidget);
  });
}
