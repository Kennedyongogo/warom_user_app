import 'package:flutter_test/flutter_test.dart';
import 'package:warom_users/main.dart';

void main() {
  testWidgets('app builds', (tester) async {
    await tester.pumpWidget(const MtaaniApp());
  });
}
