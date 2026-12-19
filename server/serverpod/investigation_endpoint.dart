// Serverpod 4 endpoint for Case Link.
//
// This file is written for a Serverpod project (`*_server` package). To use
// it, create a Serverpod project and copy this file into its
// `lib/src/endpoints/` folder, then add the `syndicate_core` package as a path
// dependency. See server/SERVERPOD.md for the exact steps.
//
// Each method returns a JSON string. That keeps the Serverpod wire contract
// small and lets the Flutter app decode the same snapshot shape that the local
// HTTP server returns.
import 'dart:convert';

import 'package:serverpod/serverpod.dart';
import 'package:syndicate_core/syndicate_core.dart';

class InvestigationEndpoint extends Endpoint {
  static final InvestigationService _service = InvestigationService();

  /// Full state of the current investigation (idle or linked).
  Future<String> state(Session session) async {
    return jsonEncode(_service.snapshot());
  }

  /// Runs observe -> extract -> link -> weave -> verify -> flag -> human gate.
  Future<String> link(Session session) async {
    return jsonEncode(_service.runLink());
  }

  /// Clears results and decisions and keeps the evidence manifest.
  Future<String> reset(Session session) async {
    return jsonEncode(_service.reset());
  }

  /// Records the investigator's decision on one claim.
  /// [status] is "approved" or "rejected". [approver] must not be empty.
  Future<String> decideClaim(
    Session session,
    String claimId,
    String status,
    String approver,
  ) async {
    try {
      return jsonEncode(_service.decideClaim(
        claimId: claimId,
        status: status,
        approver: approver,
      ));
    } on ArgumentError catch (e) {
      throw Exception(e.message);
    }
  }

  /// Recomputes evidence file hashes and checks the custody log chain.
  Future<String> verifyCustody(Session session) async {
    return jsonEncode(_service.verifyCustody());
  }

  /// Builds the reviewable case file export for one network.
  Future<String> exportCase(
    Session session,
    String networkId, {
    String exportedBy = '',
  }) async {
    try {
      return jsonEncode(_service.exportCase(networkId, exportedBy: exportedBy));
    } on ArgumentError catch (e) {
      throw Exception(e.message);
    } on StateError catch (e) {
      throw Exception(e.message);
    }
  }
}
