import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/data/models/conversation_model.dart';
import 'package:remyza/modules/home/widgets/activity_feed.dart';

import '../../../helpers/fake_data_factory.dart';

Widget _wrap(Widget child) => ScreenUtilInit(
  designSize: const Size(390, 844),
  builder: (_, _) => MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  testWidgets('shows an empty state instead of sample people', (tester) async {
    await tester.pumpWidget(_wrap(const ActivityFeed(items: [])));

    expect(find.textContaining('No activity yet'), findsOneWidget);
    expect(find.text('Alex Mercer'), findsNothing);
  });

  testWidgets('lists each conversation with its last message', (tester) async {
    final List<ConversationModel> items = FakeData.conversations
        .take(2)
        .toList();
    await tester.pumpWidget(_wrap(ActivityFeed(items: items)));

    for (final c in items) {
      expect(find.text(c.name), findsOneWidget);
      if (c.lastMessage.isNotEmpty) {
        expect(find.text(c.lastMessage), findsWidgets);
      }
    }
  });
}
