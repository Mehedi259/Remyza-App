import 'package:remyza/data/models/contact_model.dart';
import 'package:remyza/data/models/conversation_model.dart';
import 'package:remyza/data/models/lead_model.dart';
import 'package:remyza/data/models/message_model.dart';
import 'package:remyza/data/models/user_model.dart';

/// Backend-shaped JSON samples (from `app_api_cl.md`) parsed through the
/// real model factories.
class FakeData {
  FakeData._();

  static const userJson = {
    'id': 12,
    'phone_number': '+15550123456',
    'email': 'alex@example.com',
    'full_name': 'Alex Johnson',
    'city': 'Austin',
    'country': 'United States',
    'country_code': '+1',
    'timezone': 'America/Chicago',
    'profile_picture': null,
    'user_type': 'CLIENT',
    'is_phone_verified': true,
  };

  static UserModel get user => UserModel.fromJson(Map.of(userJson));

  static Map<String, dynamic> leadJson({
    int id = 1,
    String name = 'John Doe',
    String phone = '+15552345678',
    String stage = 'hot',
  }) => {
    'id': id,
    'contact': 31,
    'full_name': name,
    'contact_number': phone,
    'email': 'john.doe@example.com',
    'business_name': 'Doe LLC',
    'notes': '',
    'source': 'sentdm',
    'stage': stage,
    'score': 92,
    'score_percentage': 92,
    'days_in_pipeline': 5,
    'total_messages': 12,
    'inbound_message_count': 6,
    'outbound_message_count': 6,
    'response_rate': 100,
    'ai_enabled': true,
    'is_opted_out': false,
    'last_message_at': DateTime.now().toUtc().toIso8601String(),
    'last_activity_time_ago': '2 minutes ago',
    'created_at': '2026-10-14T10:00:00Z',
    'updated_at': '2026-10-19T09:13:00Z',
  };

  static Map<String, dynamic> messageJson({
    int id = 550,
    String content = '2pm works great! Looking forward to it.',
    String direction = 'inbound',
  }) => {
    'id': id,
    'conversation': 12,
    'direction': direction,
    'sender': '+15552345678',
    'recipient': '+15550147382',
    'message_type': 'text',
    'content': content,
    'provider_status': 'delivered',
    'status': 'delivered',
    'is_ai_generated': false,
    'metadata': {},
    'created_at': '2026-10-19T09:13:00Z',
    'time_ago': '2 minutes ago',
  };

  static Map<String, dynamic> leadDetailJson() => {
    ...leadJson(),
    'summary': 'Interested in premium plan; asked about pricing twice.',
    'metadata': {},
    'activities': [
      {
        'id': 101,
        'activity_type': 'stage_changed',
        'title': 'Status changed to Hot',
        'description': 'Lead status changed from warm to hot.',
        'metadata': {'from': 'warm', 'to': 'hot'},
        'created_at': '2026-10-19T09:13:00Z',
        'time_ago': 'today',
      },
    ],
    'conversation': [
      messageJson(id: 549, content: 'Hi, what does the premium plan cost?'),
      messageJson(id: 550, content: 'It is \$79/month.', direction: 'outbound'),
    ],
  };

  static Map<String, dynamic> inboxJson({
    int id = 1,
    String name = 'John Doe',
    String phone = '+15552345678',
    int unread = 2,
  }) => {
    ...leadJson(id: id, name: name, phone: phone),
    'last_message': messageJson(),
    'unread_messages': unread,
  };

  static Map<String, dynamic> contactJson({
    int id = 31,
    String name = 'John Doe',
    String phone = '5552345678',
  }) => {
    'id': id,
    'full_name': name,
    'country_code': '+1',
    'phone_number': phone,
    'contact_number': '+1$phone',
    'email': 'john.doe@example.com',
    'business_name': 'Doe LLC',
    'notes': '',
    'source': 'manual',
    'is_lead': false,
    'lead_id': null,
    'created_at': '2026-10-19T09:15:22Z',
    'updated_at': '2026-10-19T09:15:22Z',
  };

  static List<LeadModel> get leads => [
    LeadModel.fromJson(leadJson()),
    LeadModel.fromJson(leadJson(id: 2, name: 'Sarah Mitchell', phone: '+15553456789', stage: 'warm')),
    LeadModel.fromJson(leadJson(id: 3, name: 'Robert Park', phone: '+15554567890', stage: 'cold')),
  ];

  static List<ConversationModel> get conversations => [
    ConversationModel.fromInboxJson(inboxJson()),
    ConversationModel.fromInboxJson(
      inboxJson(id: 2, name: 'Sarah Mitchell', phone: '+15553456789', unread: 0),
    ),
  ];

  static List<MessageModel> get messages => [
    MessageModel.fromJson(messageJson(id: 549, content: 'Hi, what does the premium plan cost?')),
    MessageModel.fromJson(messageJson(id: 550, content: 'It is \$79/month.', direction: 'outbound')),
  ];

  static List<ContactModel> get contacts => [
    ContactModel.fromJson(contactJson()),
    ContactModel.fromJson(contactJson(id: 32, name: 'Amy Lin', phone: '5555678901')),
  ];
}
