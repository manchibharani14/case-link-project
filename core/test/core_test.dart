import 'package:syndicate_core/syndicate_core.dart';
import 'package:test/test.dart';

Complaint _complaint(String id, String text) {
  return Complaint(
    id: id,
    victimName: 'Test Victim',
    district: 'Pune',
    state: 'Maharashtra',
    filedAt: '2026-12-01',
    amountLost: 1000,
    files: [
      EvidenceFile.fromContent(
        id: '$id/complaint.txt',
        name: 'complaint.txt',
        content: text,
      ),
    ],
  );
}

void main() {
  group('Synthetic dataset and extraction', () {
    test('builds 50 complaints with evidence files', () {
      final dataset = SyntheticData.build();
      expect(dataset.complaints.length, 50);
      expect(dataset.complaints.first.id, 'C01');
      expect(dataset.complaints.last.id, 'C50');
      expect(dataset.allFiles.length, greaterThan(50));
      expect(dataset.ledgerRows, isNotEmpty);
    });

    test('extracts phones, UPI IDs, accounts, domains, wallets and IPs', () {
      final c = _complaint(
        'T01',
        'Caller +91 98123 45670 asked for money.\n'
        'I paid to UPI ID wealthgain.help@ybl on the app.\n'
        'I sent Rs 5000 to account no 50100234567891 of a firm.\n'
        'The link was fastprofit-invest.xyz and the server was 103.45.67.89.\n'
        'They asked for USDT to wallet TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE.',
      );
      final occ = Extractor.extractComplaint(c).where((o) => !o.ignored).toList();
      final types = occ.map((o) => o.type).toSet();
      expect(types, containsAll(IdType.values));
      final phone = occ.firstWhere((o) => o.type == IdType.phone);
      expect(phone.value, '9812345670');
      expect(phone.line, 1);
      final upi = occ.firstWhere((o) => o.type == IdType.upi);
      expect(upi.value, 'wealthgain.help@ybl');
      final account = occ.firstWhere((o) => o.type == IdType.account);
      expect(account.value, '50100234567891');
      final domain = occ.firstWhere((o) => o.type == IdType.domain);
      expect(domain.value, 'fastprofit-invest.xyz');
      final wallet = occ.firstWhere((o) => o.type == IdType.wallet);
      expect(wallet.value, 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE');
      final ip = occ.firstWhere((o) => o.type == IdType.ip);
      expect(ip.value, '103.45.67.89');
    });

    test('reads Hindi digits and Hindi labels', () {
      final c = _complaint(
        'T02',
        'फोन नंबर +९१ ९८१२३ ४५६७० से कॉल आया।\n'
        'खाता ५०१००२३४५६७८९१ में पैसे भेजे।',
      );
      final occ = Extractor.extractComplaint(c).where((o) => !o.ignored).toList();
      final phone = occ.firstWhere((o) => o.type == IdType.phone);
      expect(phone.value, '9812345670');
      final account = occ.firstWhere((o) => o.type == IdType.account);
      expect(account.value, '50100234567891');
    });

    test('ignores helpline numbers on helpline lines', () {
      final c = _complaint(
        'T03',
        'The website listed a refund helpline 91234 50000.\n'
        'Call the caller on 98123 45670 for the offer.',
      );
      final occ = Extractor.extractComplaint(c).toList();
      final helpline = occ.firstWhere((o) => o.line == 1);
      expect(helpline.ignored, isTrue);
      expect(helpline.ignoreReason, 'Helpline number');
      final caller = occ.firstWhere((o) => o.value == '9812345670');
      expect(caller.ignored, isFalse);
    });

    test("ignores the victim's own number", () {
      final c = _complaint(
        'T04',
        'My registered mobile number is 90000 12345.\n'
        'The fraudster called from 98123 45670.',
      );
      final occ = Extractor.extractComplaint(c).toList();
      final own = occ.firstWhere((o) => o.value == '9000012345');
      expect(own.ignored, isTrue);
      expect(own.ignoreReason, "Victim's own number");
      expect(occ.firstWhere((o) => o.value == '9812345670').ignored, isFalse);
    });

    test('ignores official portals', () {
      final c = _complaint(
        'T05',
        'I checked the official portal cybercrime.gov.in for help.\n'
        'The fraud site was post-verify.in.',
      );
      final occ = Extractor.extractComplaint(c).toList();
      final official = occ.firstWhere((o) => o.value == 'cybercrime.gov.in');
      expect(official.ignored, isTrue);
      expect(official.ignoreReason, 'Official portal');
      expect(occ.firstWhere((o) => o.value == 'post-verify.in').ignored, isFalse);
    });
  });

  group('Linking', () {
    late Dataset dataset;
    late List<Occurrence> occurrences;
    late LinkResult result;

    setUpAll(() {
      dataset = SyntheticData.build();
      occurrences = Extractor.extractAll(dataset.complaints);
      result = LinkAnalyzer.analyze(dataset: dataset, occurrences: occurrences);
    });

    test('finds 3 networks of 18, 14 and 12 complaints', () {
      expect(result.networks.length, 3);
      expect(result.networks.map((n) => n.size).toList(), [18, 14, 12]);
    });

    test('leaves 6 complaints unlinked', () {
      expect(result.unlinked, ['C45', 'C46', 'C47', 'C48', 'C49', 'C50']);
    });

    test('helpline, portal and victim-own mentions do not merge cases', () {
      final merged = result.networks.fold<int>(0, (s, n) => s + n.size);
      expect(merged, 44);
      expect(result.ignoredCount, greaterThan(10));
      final helpline = result.ignoredOccurrences
          .where((o) => o.ignoreReason == 'Helpline number')
          .toList();
      // The same fake refund helpline appears in 8 complaints across networks.
      expect(helpline.map((o) => o.value).toSet(), contains('9123450000'));
      expect(helpline.length, 8);
      // Those mentions span all three networks, yet the networks stay apart.
      final ids = helpline.map((o) => o.complaintId).toList();
      expect(ids.where((id) => result.networks[0].complaintIds.contains(id)), isNotEmpty);
      expect(ids.where((id) => result.networks[1].complaintIds.contains(id)), isNotEmpty);
      expect(ids.where((id) => result.networks[2].complaintIds.contains(id)), isNotEmpty);
    });

    test('flags weak bridge C10-C45 as a dashed lead, not a merge', () {
      final lead = result.leads.firstWhere((l) => l.kind == 'weak_bridge');
      expect(lead.complaintIds, ['C10', 'C45']);
      expect(lead.shared.single.value, '9732145678');
      expect(result.unlinked, contains('C45'));
      expect(lead.evidence.length, 2);
      expect(lead.evidence.first.fileSha256.length, 64);
    });

    test('flags script similarity for C46 without merging it', () {
      final lead = result.leads.firstWhere((l) => l.kind == 'script_similarity');
      expect(lead.complaintIds, contains('C46'));
      final other = lead.complaintIds.firstWhere((id) => id != 'C46');
      expect(result.networks.firstWhere((n) => n.complaintIds.contains(other)).id,
          'NET-B');
      expect(lead.score, greaterThanOrEqualTo(0.45));
      expect(result.unlinked, contains('C46'));
    });
  });

  group('Ranking, weaving, verification and custody', () {
    late InvestigationService service;
    late Map<String, dynamic> snapshot;

    setUp(() {
      service = InvestigationService();
      snapshot = service.runLink();
    });

    test('ranks accounts by recency, money left, victims and volume', () {
      final nets = snapshot['networks'] as List;
      expect(nets.length, 3);
      final netA = nets.firstWhere((n) => n['id'] == 'NET-A') as Map;
      final accounts = (netA['accounts'] as List).cast<Map>();
      expect(accounts.length, greaterThanOrEqualTo(3));
      final top = accounts.first;
      expect(top['account'], '50100234567891');
      expect(top['victims'], 18);
      expect(top['score'] as num, inInclusiveRange(0, 100));
      // Parts add up to the score and every part has a reason.
      for (final account in accounts) {
        final parts = (account['parts'] as List).cast<Map>();
        final sum = parts.fold<double>(0, (s, p) => s + (p['points'] as num));
        expect((sum * 10).round() / 10, account['score']);
        for (final p in parts) {
          expect((p['detail'] as String).isNotEmpty, isTrue);
        }
        expect(account['score'] as num, lessThanOrEqualTo(100));
      }
      // Beneficiary reached by following money, not named in complaints.
      final benef = accounts.firstWhere((a) => a['account'] == '88001122334455');
      expect(benef['hop'], 1);
      expect(benef['citedByVictims'], isFalse);
      expect(benef['reachedFrom'], ['50100234567891']);
      // Sorted by score, ranks 1..n.
      for (var i = 1; i < accounts.length; i++) {
        expect((accounts[i - 1]['score'] as num) >= (accounts[i]['score'] as num),
            isTrue);
        expect(accounts[i]['rank'], i + 1);
      }
    });

    test('every claim cites a source line that supports it', () {
      final cases = snapshot['cases'] as Map;
      expect(cases.keys.toSet(), {'NET-A', 'NET-B', 'NET-C'});
      var total = 0;
      for (final entry in cases.entries) {
        final claims = ((entry.value as Map)['claims'] as List).cast<Map>();
        expect(claims, isNotEmpty);
        for (final claim in claims) {
          total++;
          expect(claim['verified'], isTrue, reason: claim['id']);
          final citations = (claim['citations'] as List).cast<Map>();
          expect(citations, isNotEmpty);
          for (final cit in citations) {
            expect(cit['line'] as int, greaterThan(0));
            expect((cit['quote'] as String).isNotEmpty, isTrue);
            expect((cit['fileSha256'] as String).length, 64);
            // The quote really is on that line of that file.
            final fileId = cit['fileId'] as String;
            final lines = service.registry[fileId]!.lines;
            final actual = lines[(cit['line'] as int) - 1];
            expect(Verifier.lineSupports(actual, cit['quote'] as String), isTrue);
          }
          expect(claim['status'], 'proposed');
        }
      }
      expect(total, greaterThanOrEqualTo(10));
    });

    test('verifier rejects unsupported claims', () {
      final registry = service.registry;
      final claim = Claim(
        id: 'CLM-TEST',
        networkId: 'NET-A',
        kind: 'test',
        text: 'Account 50100234567891 got the money.',
        citations: [
          Citation(
            fileId: 'C01/complaint.txt',
            fileLabel: 'complaint.txt',
            line: 1,
            quote: 'Complaint to Cyber Crime Portal',
            fileSha256: registry['C01/complaint.txt']!.sha256,
            complaintId: 'C01',
          ),
        ],
        mustContain: ['50100234567891'],
        verified: false,
      );
      final result = Verifier.verifyClaim(claim, registry);
      expect(result.ok, isFalse);
      expect(result.issues.first, contains('none of the cited lines contains'));
      // A citation outside the file is rejected too.
      final outside = Claim(
        id: 'CLM-TEST2',
        networkId: 'NET-A',
        kind: 'test',
        text: 'x',
        citations: [
          Citation(
            fileId: 'C01/complaint.txt',
            fileLabel: 'complaint.txt',
            line: 999,
            quote: 'x',
            fileSha256: registry['C01/complaint.txt']!.sha256,
            complaintId: 'C01',
          ),
        ],
        mustContain: const [],
        verified: false,
      );
      expect(Verifier.verifyClaim(outside, registry).ok, isFalse);
    });

    test('agent fixes a rejected draft citation and passes on retry', () {
      final summary = snapshot['summary'] as Map;
      expect(summary['selfCorrections'], 3);
      final cases = snapshot['cases'] as Map;
      for (final entry in cases.entries) {
        final caseMap = entry.value as Map;
        final corrections = (caseMap['corrections'] as List).cast<Map>();
        expect(corrections.length, 1);
        expect(corrections.single['rejectedBecause'], isNotEmpty);
        expect(corrections.single['fix'], contains('Retried'));
        final flow = (caseMap['claims'] as List)
            .cast<Map>()
            .firstWhere((c) => c['kind'] == 'money_flow');
        expect(flow['verified'], isTrue);
        final files = (flow['citations'] as List).map((c) => c['fileId']).toSet();
        expect(files, {'ledger/ledger.csv'});
      }
    });

    test('human gate needs a name and records the approval', () {
      final cases = snapshot['cases'] as Map;
      final firstClaim = ((cases['NET-A'] as Map)['claims'] as List).first as Map;
      final claimId = firstClaim['id'] as String;

      expect(
        () => service.decideClaim(claimId: claimId, status: 'approved', approver: '  '),
        throwsArgumentError,
      );
      expect(
        () => service.decideClaim(claimId: 'CLM-NOPE', status: 'approved', approver: 'Inspector Rao'),
        throwsArgumentError,
      );

      final after = service.decideClaim(
        claimId: claimId,
        status: 'approved',
        approver: 'Inspector Rao',
      );
      final updated = (((after['cases'] as Map)['NET-A'] as Map)['claims'] as List)
          .cast<Map>()
          .firstWhere((c) => c['id'] == claimId);
      expect(updated['status'], 'approved');
      expect(updated['approvedBy'], 'Inspector Rao');
      expect(updated['approvedAt'], isNotNull);
      expect((after['summary'] as Map)['approvedClaims'], 1);
      final entries = ((after['custody'] as Map)['entries'] as List).cast<Map>();
      expect(entries.last['action'], 'claim.approved');
      expect(entries.last['actor'], 'Inspector Rao');
    });

    test('custody check passes and detects a changed file or log entry', () {
      final verified = service.verifyCustody();
      final report = (verified['custody'] as Map)['report'] as Map;
      expect(report['ok'], isTrue);
      expect(report['filesChecked'], service.dataset.allFiles.length);
      expect(report['issues'], isEmpty);

      // Tamper 1: change evidence content but keep the old manifest hash.
      final original = service.dataset.complaints.first.files.first;
      final index = service.dataset.complaints.first.files.indexOf(original);
      final tampered = EvidenceFile(
        id: original.id,
        name: original.name,
        content: '${original.content}\nA line added later.',
        sha256: original.sha256,
      );
      service.dataset.complaints.first.files[index] = tampered;
      final afterFileTamper = CustodyVerifier.verify(
        dataset: service.dataset,
        log: service.custody,
      );
      expect(afterFileTamper.ok, isFalse);
      expect(afterFileTamper.issues.first, contains('hash mismatch'));
      service.dataset.complaints.first.files[index] = original;

      // Tamper 2: edit a custody log entry after it was written.
      final log = service.custody;
      final last = log.entries.removeLast();
      log.entries.add(CustodyEntry(
        seq: last.seq,
        at: last.at,
        actor: last.actor,
        action: last.action,
        detail: 'edited detail',
        prevHash: last.prevHash,
        hash: last.hash,
      ));
      final afterLogTamper = CustodyVerifier.verify(
        dataset: service.dataset,
        log: log,
      );
      expect(afterLogTamper.ok, isFalse);
      expect(
        afterLogTamper.issues.any((i) => i.contains('does not match its content')),
        isTrue,
      );
    });

    test('export lists approved claims, citations and file hashes', () {
      final cases = snapshot['cases'] as Map;
      final claimId =
          (((cases['NET-A'] as Map)['claims'] as List).first as Map)['id'] as String;
      service.decideClaim(claimId: claimId, status: 'approved', approver: 'Inspector Rao');
      final export = service.exportCase('NET-A', exportedBy: 'Inspector Rao');

      expect(export['syntheticData'], isTrue);
      expect(export['exportedBy'], 'Inspector Rao');
      final claims = (export['claims'] as List).cast<Map>();
      final approved = claims.where((c) => c['status'] == 'approved').toList();
      expect(approved.length, 1);
      expect(approved.single['approvedBy'], 'Inspector Rao');
      final manifest = (export['manifest'] as List).cast<Map>();
      expect(manifest.length, service.dataset.allFiles.length);
      for (final f in manifest) {
        expect((f['sha256'] as String).length, 64);
      }
      final caseText = export['caseText'] as String;
      expect(caseText, contains('CASE FILE NET-A'));
      expect(caseText, contains('[approved]'));
      expect(caseText, contains('reviewed by Inspector Rao'));
      expect((export['notice'] as String), contains('63(4)'));
      final entries = ((export['custody'] as Map)['entries'] as List).cast<Map>();
      expect(entries.last['action'], 'case.exported');
    });

    test('reset returns to the first-run state without losing the manifest', () {
      final reset = service.reset();
      expect(reset['status'], 'idle');
      expect((reset['summary'] as Map)['networks'], 0);
      expect((reset['summary'] as Map)['complaints'], 50);
      expect(((reset['custody'] as Map)['files'] as List).length,
          service.dataset.allFiles.length);
    });
  });
}
