/// DRF page: `{count, next, previous, results}`. [raw] keeps extra keys such
/// as the lead stage counts.
class Paginated<T> {
  final int count;
  final String? next;
  final String? previous;
  final List<T> results;
  final Map<String, dynamic> raw;

  const Paginated({
    required this.count,
    required this.results,
    this.next,
    this.previous,
    this.raw = const {},
  });

  bool get hasMore => next != null && next!.isNotEmpty;

  factory Paginated.fromJson(
    dynamic json,
    T Function(Map<String, dynamic> item) fromItem,
  ) {
    // Some list endpoints are not paginated and return a plain array.
    if (json is List) {
      final items = json.whereType<Map>().map((e) => fromItem(Map<String, dynamic>.from(e))).toList();
      return Paginated(count: items.length, results: items);
    }
    final map = json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{};
    final results = (map['results'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => fromItem(Map<String, dynamic>.from(e)))
        .toList();
    return Paginated(
      count: (map['count'] as num?)?.toInt() ?? results.length,
      next: map['next'] as String?,
      previous: map['previous'] as String?,
      results: results,
      raw: map,
    );
  }
}
