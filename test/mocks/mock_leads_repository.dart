import 'package:flutter/material.dart';
import 'package:remyza/core/interfaces/i_leads_repository.dart';
import 'package:remyza/data/models/activity_model.dart';
import 'package:remyza/data/models/lead_model.dart';
import 'package:remyza/data/models/paginated.dart';

import '../helpers/fake_data_factory.dart';

class MockLeadsRepository implements ILeadsRepository {
  final List<LeadModel> leads = FakeData.leads;
  final Map<String, List<ActivityModel>> _local = {};

  @override
  Future<LeadsPage> getLeads({
    String? stage,
    String? search,
    int page = 1,
  }) async {
    final filtered = stage == null
        ? leads
        : leads.where((l) => l.status == stage).toList();
    return LeadsPage(
      page: Paginated(count: filtered.length, results: filtered),
      hotCount: leads.where((l) => l.status == 'hot').length,
      warmCount: leads.where((l) => l.status == 'warm').length,
      coldCount: leads.where((l) => l.status == 'cold').length,
    );
  }

  @override
  Future<LeadModel?> getLeadById(String id) async {
    if (id != '1') {
      for (final lead in leads) {
        if (lead.id == id) return lead;
      }
      return null;
    }
    final lead = LeadModel.fromJson(FakeData.leadDetailJson());
    return lead.copyWith(
      activities: [...localActivities(id), ...lead.activities],
    );
  }

  @override
  Future<LeadModel> updateLead(String id, {String? stage, int? score}) async {
    final index = leads.indexWhere((l) => l.id == id);
    leads[index] = leads[index].copyWith(status: stage, stage: stage);
    return leads[index];
  }

  @override
  Future<LeadStats> getStats() async => LeadStats(
    total: leads.length,
    hot: leads.where((l) => l.status == 'hot').length,
    warm: leads.where((l) => l.status == 'warm').length,
    cold: leads.where((l) => l.status == 'cold').length,
  );

  final List<String> notes = [];

  @override
  Future<ActivityModel> addNote(String leadId, String text) async {
    notes.add(text);
    return ActivityModel(
      id: 'note_${notes.length}',
      title: 'Note Added',
      description: text,
      time: 'just now',
      icon: Icons.note_alt_outlined,
    );
  }

  @override
  Future<void> addLeadActivity(String leadId, ActivityModel activity) async {
    _local.putIfAbsent(leadId, () => []).insert(0, activity);
  }

  @override
  List<ActivityModel> localActivities(String leadId) =>
      _local[leadId] ?? const [];
}
