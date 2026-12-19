import '../../data/models/lead_model.dart';
import '../../data/models/activity_model.dart';
import '../../data/models/paginated.dart';

class LeadStats {
  final int total;
  final int hot;
  final int warm;
  final int cold;
  final int optedOut;
  final int messagesSent;
  final int aiReplies;

  const LeadStats({
    this.total = 0,
    this.hot = 0,
    this.warm = 0,
    this.cold = 0,
    this.optedOut = 0,
    this.messagesSent = 0,
    this.aiReplies = 0,
  });
}

/// A page of leads plus the server-side Hot/Warm/Cold counts (which ignore
/// the `stage` filter).
class LeadsPage {
  final Paginated<LeadModel> page;
  final int hotCount;
  final int warmCount;
  final int coldCount;

  const LeadsPage({
    required this.page,
    this.hotCount = 0,
    this.warmCount = 0,
    this.coldCount = 0,
  });
}

abstract class ILeadsRepository {
  /// [stage] accepts the groups `hot`/`warm`/`cold` or any raw stage.
  Future<LeadsPage> getLeads({String? stage, String? search, int page = 1});
  Future<LeadModel?> getLeadById(String id);
  Future<LeadModel> updateLead(String id, {String? stage, int? score});
  Future<LeadStats> getStats();

  // TODO(api): the backend has no endpoint for notes or reminders; activities
  // added here are kept in memory only.
  Future<void> addLeadActivity(String leadId, ActivityModel activity);

  /// Saves a note on the lead (`POST /leads/{id}/notes/`) and returns the
  /// activity the server created.
  Future<ActivityModel> addNote(String leadId, String text);
  List<ActivityModel> localActivities(String leadId);
}
