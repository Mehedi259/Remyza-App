import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/data/models/contact_model.dart';
import 'package:remyza/data/models/conversation_model.dart';
import 'package:remyza/data/models/lead_model.dart';
import 'package:remyza/data/models/message_model.dart';
import 'package:remyza/data/models/settings_models.dart';

import '../../helpers/fake_data_factory.dart';

void main() {
  test('LeadModel.fromJson maps the backend lead', () {
    final lead = LeadModel.fromJson(FakeData.leadDetailJson());
    expect(lead.id, '1');
    expect(lead.name, 'John Doe');
    expect(lead.phone, '+15552345678');
    expect(lead.status, 'hot');
    expect(lead.score, 0.92);
    expect(lead.responseRate, 1.0);
    expect(lead.messageCount, 12);
    expect(lead.source, 'SMS');
    expect(lead.aiInsight, startsWith('Interested'));
    expect(lead.activities.single.title, 'Status changed to Hot');
    expect(lead.messages.length, 2);
    expect(lead.messages.last.isMe, isTrue);
  });

  test('stages are grouped into hot / warm / cold', () {
    expect(LeadModel.groupStage('qualified'), 'warm');
    expect(LeadModel.groupStage('new'), 'cold');
    expect(LeadModel.groupStage('contacted'), 'cold');
    expect(LeadModel.groupStage('hot'), 'hot');
  });

  test('ConversationModel.fromInboxJson uses the lead id and last message', () {
    final c = ConversationModel.fromInboxJson(FakeData.inboxJson());
    expect(c.id, '1');
    expect(c.lastMessage, '2pm works great! Looking forward to it.');
    expect(c.unreadCount, 2);
    expect(c.leadStatus, 'hot');
  });

  test('MessageModel.fromJson maps direction and AI flag', () {
    final m = MessageModel.fromJson(FakeData.messageJson(direction: 'outbound'));
    expect(m.isMe, isTrue);
    expect(m.isSentByAi, isFalse);
    expect(m.text, '2pm works great! Looking forward to it.');
  });

  test('ContactModel.fromJson keeps number parts for editing', () {
    final c = ContactModel.fromJson(FakeData.contactJson());
    expect(c.phone, '+15552345678');
    expect(c.countryCode, '+1');
    expect(c.phoneNumber, '5552345678');
    expect(c.businessName, 'Doe LLC');
    expect(c.status, 'New');
  });

  test('PlanProgressModel accepts the GET /me array bug for plan_type', () {
    final plan = PlanProgressModel.fromJson(const {
      'has_active_subscription': true,
      'plan_type': ['paid'],
      'expires_at': ['2026-11-19T00:00:00Z'],
    });
    expect(plan.planType, 'paid');
    expect(plan.expiresAt, isNotNull);
  });
}
