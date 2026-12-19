import '../../core/constants/api_endpoints.dart';
import '../../core/interfaces/i_leads_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/activity_model.dart';
import '../models/lead_model.dart';
import '../models/paginated.dart';

class LeadsRepositoryImpl implements ILeadsRepository {
  final ApiClient _api;

  LeadsRepositoryImpl(this._api);

  final Map<String, List<ActivityModel>> _localActivities = {};

  @override
  Future<LeadsPage> getLeads({
    String? stage,
    String? search,
    int page = 1,
  }) async {
    final body = await _api.get(
      ApiEndpoints.leads,
      query: {'stage': stage, 'search': search, 'page': page},
    );
    final paginated = Paginated.fromJson(body, LeadModel.fromJson);
    return LeadsPage(
      page: paginated,
      hotCount: paginated.raw.integer('hot_count'),
      warmCount: paginated.raw.integer('warm_count'),
      coldCount: paginated.raw.integer('cold_count'),
    );
  }

  @override
  Future<LeadModel?> getLeadById(String id) async {
    final body = await _api.get(ApiEndpoints.lead(id));
    if (body is! Map) return null;
    final lead = LeadModel.fromJson(Map<String, dynamic>.from(body));
    final local = localActivities(id);
    return local.isEmpty
        ? lead
        : lead.copyWith(activities: [...local, ...lead.activities]);
  }

  @override
  Future<LeadModel> updateLead(String id, {String? stage, int? score}) async {
    final body = await _api.patch(
      ApiEndpoints.lead(id),
      body: {'stage': ?stage, 'score': ?score},
    );
    return LeadModel.fromJson(Map<String, dynamic>.from(body as Map));
  }

  @override
  Future<LeadStats> getStats() async {
    final body = await _api.get(ApiEndpoints.leadsStats);
    final json = body is Map
        ? Map<String, dynamic>.from(body)
        : <String, dynamic>{};
    return LeadStats(
      total: json.integer('total'),
      hot: json.integer('hot'),
      warm: json.integer('warm'),
      cold: json.integer('cold'),
      optedOut: json.integer('opted_out'),
      messagesSent: json.integer('messages_sent'),
      aiReplies: json.integer('ai_replies'),
    );
  }

  @override
  Future<ActivityModel> addNote(String leadId, String text) async {
    final body = await _api.post(
      ApiEndpoints.leadNotes(leadId),
      body: {'text': text},
    );
    final json = body is Map
        ? Map<String, dynamic>.from(body)
        : <String, dynamic>{};
    return ActivityModel.fromJson(json);
  }

  @override
  Future<void> addLeadActivity(String leadId, ActivityModel activity) async {
    _localActivities.putIfAbsent(leadId, () => []).insert(0, activity);
  }

  @override
  List<ActivityModel> localActivities(String leadId) =>
      List.unmodifiable(_localActivities[leadId] ?? const []);
}
