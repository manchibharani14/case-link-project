import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'download/download.dart';

/// Holds the snapshot from the backend (or the offline core) and the small
/// amount of view state: active tab, selected network, investigator name.
class AppState extends ChangeNotifier {
  final SyndicateApi api = SyndicateApi();

  Map<String, dynamic>? snapshot;
  bool loading = true;
  bool linking = false;
  bool exporting = false;
  bool verifying = false;
  String? loadError;
  String? lastExportName;
  String? lastExportNote;
  int tab = 0;
  int linkAnim = 0;
  String selectedNetworkId = 'NET-A';
  final TextEditingController investigatorName = TextEditingController();

  static const List<String> tabLabels = [
    'Overview',
    'Networks',
    'Case file',
    'Leads',
    'Custody',
  ];

  bool get linked => snapshot?['status'] == 'linked';
  String get transport => api.transport;

  Map<String, dynamic> get summary {
    final s = snapshot?['summary'];
    if (s is Map) return s.cast<String, dynamic>();
    return const {};
  }

  Future<void> init() async {
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      snapshot = await api.loadState();
    } catch (e) {
      loadError = _clean(e);
    }
    loading = false;
    notifyListeners();
  }

  void goTab(int index) {
    if (tab == index) return;
    tab = index;
    notifyListeners();
  }

  void selectNetwork(String id) {
    if (selectedNetworkId == id) return;
    selectedNetworkId = id;
    notifyListeners();
  }

  Future<void> link() async {
    if (linking) return;
    linking = true;
    lastExportName = null;
    lastExportNote = null;
    loadError = null;
    notifyListeners();
    try {
      snapshot = await api.link();
      linkAnim++;
      final nets = _list(snapshot?['networks']);
      if (nets.isNotEmpty &&
          !nets.any((n) => n['id'] == selectedNetworkId)) {
        selectedNetworkId = nets.first['id'] as String;
      }
    } catch (e) {
      loadError = _clean(e);
    }
    linking = false;
    notifyListeners();
  }

  Future<void> reset() async {
    if (linking) return;
    try {
      snapshot = await api.reset();
      selectedNetworkId = 'NET-A';
      lastExportName = null;
      lastExportNote = null;
      linkAnim++;
      tab = 0;
    } catch (e) {
      loadError = _clean(e);
    }
    notifyListeners();
  }

  /// Returns an error message, or null on success.
  Future<String?> decide(String claimId, String status) async {
    final name = investigatorName.text.trim();
    if (name.isEmpty) {
      return 'Enter the investigator name first. The gate needs a named person.';
    }
    try {
      snapshot = await api.decide(
        claimId: claimId,
        status: status,
        approver: name,
      );
      notifyListeners();
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  Future<String?> verifyCustody() async {
    if (verifying) return null;
    verifying = true;
    notifyListeners();
    try {
      snapshot = await api.verifyCustody();
      verifying = false;
      notifyListeners();
      return null;
    } catch (e) {
      verifying = false;
      notifyListeners();
      return _clean(e);
    }
  }

  Future<String?> exportSelected() async {
    if (exporting) return null;
    exporting = true;
    notifyListeners();
    try {
      final data = await api.exportCase(selectedNetworkId, investigatorName.text.trim());
      final map = Map<String, dynamic>.from(data);
      final json = const JsonEncoder.withIndent('  ').convert(map);
      final filename = '${selectedNetworkId}_case_file.json';
      downloadText(filename, json);
      lastExportName = filename;
      final custody = map['custody'];
      var entries = 0;
      if (custody is Map && custody['entries'] is List) {
        entries = (custody['entries'] as List).length;
      }
      lastExportNote = 'Saved $filename · ${map['claims'] is List ? (map['claims'] as List).length : 0} claims · custody log with $entries entries · file hashes included';
      snapshot = await api.loadState();
      exporting = false;
      notifyListeners();
      return null;
    } catch (e) {
      exporting = false;
      notifyListeners();
      return _clean(e);
    }
  }

  static String _clean(Object e) {
    var s = e.toString();
    if (s.startsWith('Exception: ')) s = s.substring(11);
    if (s.startsWith('Bad state: ')) s = s.substring(11);
    if (s.startsWith('Invalid argument(s): ')) s = s.substring(21);
    return s;
  }

  static List<Map<String, dynamic>> _list(dynamic value) {
    if (value is List) return value.map((e) => (e as Map).cast<String, dynamic>()).toList();
    return const [];
  }

  @override
  void dispose() {
    investigatorName.dispose();
    super.dispose();
  }
}
