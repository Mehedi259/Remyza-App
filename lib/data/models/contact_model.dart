import 'package:flutter/material.dart';
import '../../core/utils/extensions.dart';

class ContactModel {
  final String id;
  final String name;
  final String initials;
  final String phone;
  final String email;
  final String status; // 'Active', 'New', 'No Reply' — display only, not stored by the backend
  final Color avatarColor;
  final Color statusColor;
  final String? imagePath; // local only, the backend has no contact photo
  // Backend fields
  final String countryCode;
  final String phoneNumber; // as entered, without country code
  final String businessName;
  final String notes;
  final String source;
  final bool isLead;
  final int? leadId;

  const ContactModel({
    required this.id,
    required this.name,
    required this.initials,
    required this.phone,
    required this.email,
    required this.status,
    required this.avatarColor,
    required this.statusColor,
    this.imagePath,
    this.countryCode = '',
    this.phoneNumber = '',
    this.businessName = '',
    this.notes = '',
    this.source = '',
    this.isLead = false,
    this.leadId,
  });

  /// Parses a backend contact. `phone` is the normalised E.164
  /// `contact_number`. Contacts that became leads are shown as "Active".
  factory ContactModel.fromJson(Map<String, dynamic> json) {
    final number = json.str('contact_number');
    final name = json.str('full_name').isNotEmpty ? json.str('full_name') : number;
    final isLead = json.boolean('is_lead');
    return ContactModel(
      id: json.str('id'),
      name: name,
      initials: name.initials,
      phone: number,
      email: json.str('email'),
      status: isLead ? 'Active' : 'New',
      avatarColor: name.avatarColor,
      statusColor: isLead ? const Color(0xFF22C55E) : const Color(0xFF3B82F6),
      countryCode: json.str('country_code'),
      phoneNumber: json.str('phone_number'),
      businessName: json.str('business_name'),
      notes: json.str('notes'),
      source: json.str('source'),
      isLead: isLead,
      leadId: json['lead_id'] is num ? (json['lead_id'] as num).toInt() : null,
    );
  }

  ContactModel copyWith({
    String? id,
    String? name,
    String? initials,
    String? phone,
    String? email,
    String? status,
    Color? avatarColor,
    Color? statusColor,
    String? imagePath,
  }) {
    return ContactModel(
      id: id ?? this.id,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      status: status ?? this.status,
      avatarColor: avatarColor ?? this.avatarColor,
      statusColor: statusColor ?? this.statusColor,
      imagePath: imagePath ?? this.imagePath,
      countryCode: countryCode,
      phoneNumber: phoneNumber,
      businessName: businessName,
      notes: notes,
      source: source,
      isLead: isLead,
      leadId: leadId,
    );
  }
}
