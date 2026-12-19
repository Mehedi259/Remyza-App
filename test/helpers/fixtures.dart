import 'dart:convert';
import 'dart:io';

/// Loads `test/fixtures/billing/<name>.json` (copied from the backend
/// contract, iap plan backend §13).
Map<String, dynamic> billingFixture(String name) =>
    jsonDecode(File('test/fixtures/billing/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// The `data` of an enveloped fixture (or the body itself).
Map<String, dynamic> billingFixtureData(String name) {
  final json = billingFixture(name);
  return json['data'] is Map ? Map<String, dynamic>.from(json['data'] as Map) : json;
}
