import 'format.dart';
import 'models.dart';
import 'verify.dart';

class WeaveResult {
  final String networkId;
  final List<Claim> claims;
  final List<TimelineEvent> timeline;
  final List<Correction> corrections;
  final int rejectedDrafts;

  WeaveResult({
    required this.networkId,
    required this.claims,
    required this.timeline,
    required this.corrections,
    required this.rejectedDrafts,
  });

  int get verifiedClaims => claims.where((c) => c.verified).length;
}

/// Builds the case file for one network: a timeline plus claims that each
/// cite evidence lines. One draft claim is made with a wrong citation on
/// purpose; the verifier rejects it and the scripted agent repairs it.
class CaseWeaver {
  static WeaveResult weave({
    required Network network,
    required Dataset dataset,
    required List<Occurrence> occurrences,
    required Map<String, EvidenceFile> registry,
  }) {
    final letter = network.id.replaceFirst('NET-', '');
    var claimSeq = 0;
    String nextClaimId() => 'CLM-$letter-${(++claimSeq).toString().padLeft(2, '0')}';

    final claims = <Claim>[];
    final corrections = <Correction>[];
    var rejectedDrafts = 0;

    Citation citeOccurrence(Occurrence o) {
      final file = registry[o.fileId]!;
      return Citation(
        fileId: o.fileId,
        fileLabel: o.fileName,
        line: o.line,
        quote: o.lineText,
        fileSha256: file.sha256,
        complaintId: o.complaintId,
      );
    }

    // Citations for a shared identifier: first line from up to 3 complaints.
    List<Citation> citationsFor(SharedIdentifier g, {int max = 3}) {
      final out = <Citation>[];
      final seen = <String>{};
      for (final o in g.occurrences) {
        if (!seen.add(o.complaintId)) continue;
        out.add(citeOccurrence(o));
        if (out.length >= max) break;
      }
      return out;
    }

    // ---- Claims from shared identifiers --------------------------------
    final priority = <IdType, int>{
      IdType.phone: 0,
      IdType.upi: 1,
      IdType.account: 2,
      IdType.wallet: 3,
      IdType.domain: 4,
      IdType.ip: 5,
    };
    final shared = [...network.shared]..sort((a, b) {
        final bySupport = b.support.compareTo(a.support);
        if (bySupport != 0) return bySupport;
        return (priority[a.type] ?? 9).compareTo(priority[b.type] ?? 9);
      });

    for (final g in shared) {
      final n = g.support;
      final String text;
      switch (g.type) {
        case IdType.phone:
          text = '$n complaints name phone ${g.display} as the caller or contact.';
          break;
        case IdType.upi:
          text = '$n complaints name UPI ID ${g.value} as the collection handle.';
          break;
        case IdType.account:
          text = '$n complaints name account ${g.value} for transfers.';
          break;
        case IdType.wallet:
          text = '$n complaints name wallet ${g.value} for crypto payments.';
          break;
        case IdType.domain:
          text = '$n complaints name website ${g.value}.';
          break;
        case IdType.ip:
          text = '$n complaints name IP address ${g.value}.';
          break;
      }
      final id = nextClaimId();
      final citations = citationsFor(g);
      final draft = Claim(
        id: id,
        networkId: network.id,
        kind: 'link_${g.type.name}',
        text: text,
        citations: citations,
        mustContain: [g.value],
        verified: false,
      );
      final result = Verifier.verifyClaim(draft, registry);
      claims.add(Claim(
        id: draft.id,
        networkId: draft.networkId,
        kind: draft.kind,
        text: draft.text,
        citations: draft.citations,
        mustContain: draft.mustContain,
        verified: result.ok,
      ));
    }

    // ---- Ledger flow claim, with a wrong first draft -------------------
    final rows = dataset.ledgerRows;
    final rowsById = {for (final r in rows) r.txnId: r};
    final ledgerFile = dataset.ledgerFile;

    Citation citeLedgerRow(LedgerRow r) {
      final lines = ledgerFile.lines;
      return Citation(
        fileId: ledgerFile.id,
        fileLabel: ledgerFile.name,
        line: r.line,
        quote: lines[r.line - 1].trim(),
        fileSha256: ledgerFile.sha256,
        complaintId: '',
      );
    }

    final accountPool = network.accounts.where((a) => a.debits > 0).toList();
    final accountPoolSorted = [...accountPool]
      ..sort((a, b) => b.inflow.compareTo(a.inflow));
    if (accountPoolSorted.isNotEmpty) {
      final account = accountPoolSorted.first;
      final outRows = rows.where((r) => r.from == account.account).toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
      final inRows = rows.where((r) => r.to == account.account).toList();
      if (outRows.isNotEmpty && inRows.isNotEmpty) {
        final top = outRows.first;
        final firstCredit = inRows.first;
        final id = nextClaimId();
        final text =
            'Ledger shows account ${account.account} received ${formatInr(account.inflow)} in ${account.credits} credits and sent ${formatInr(account.outflow)} onward, including ${formatInr(top.amount)} to account ${top.to}.';
        final must = <String>[firstCredit.txnId, top.txnId];

        // Draft 0: the scripted agent guesses the header line (line 1) for
        // the first citation. The verifier rejects it.
        final wrongCitation = Citation(
          fileId: ledgerFile.id,
          fileLabel: ledgerFile.name,
          line: 1,
          quote: ledgerFile.lines.first.trim(),
          fileSha256: ledgerFile.sha256,
          complaintId: '',
        );
        final draft0 = Claim(
          id: id,
          networkId: network.id,
          kind: 'money_flow',
          text: text,
          citations: [wrongCitation, citeLedgerRow(top)],
          mustContain: must,
          verified: false,
        );
        final rejected = Verifier.verifyClaim(draft0, registry);
        if (!rejected.ok) {
          rejectedDrafts++;
          // Repair: find the line that holds the first credit's transaction
          // id and cite it instead.
          final correct = citeLedgerRow(rowsById[firstCredit.txnId] ?? firstCredit);
          final fixed = Claim(
            id: id,
            networkId: network.id,
            kind: 'money_flow',
            text: text,
            citations: [correct, citeLedgerRow(top)],
            mustContain: must,
            verified: false,
          );
          final recheck = Verifier.verifyClaim(fixed, registry);
          corrections.add(Correction(
            claimId: id,
            rejectedBecause: rejected.issues.first,
            fix: 'Retried with ${ledgerFile.name} line ${correct.line} (${firstCredit.txnId}).',
          ));
          claims.add(Claim(
            id: fixed.id,
            networkId: fixed.networkId,
            kind: fixed.kind,
            text: fixed.text,
            citations: fixed.citations,
            mustContain: fixed.mustContain,
            verified: recheck.ok,
          ));
        } else {
          claims.add(draft0);
        }
      }
    }

    // ---- Timeline ------------------------------------------------------
    final byId = {for (final c in dataset.complaints) c.id: c};
    final members = network.complaintIds
        .where(byId.containsKey)
        .map((id) => byId[id]!)
        .toList()
      ..sort((a, b) => a.filedAt.compareTo(b.filedAt));
    final timeline = <TimelineEvent>[];

    String complaintForFile(String fileId) {
      final slash = fileId.indexOf('/');
      if (slash <= 0) return '';
      return fileId.substring(0, slash);
    }

    Citation? findLine(String fileId, String must) {
      final file = registry[fileId];
      if (file == null) return null;
      final lines = file.lines;
      for (var i = 0; i < lines.length; i++) {
        if (Verifier.lineSupports(lines[i], must)) {
          return Citation(
            fileId: file.id,
            fileLabel: file.name,
            line: i + 1,
            quote: lines[i].trim(),
            fileSha256: file.sha256,
            complaintId: complaintForFile(file.id),
          );
        }
      }
      return null;
    }

    if (members.isNotEmpty) {
      final first = members.first;
      final last = members.last;
      final firstCite = findLine(first.primaryFile.id, 'Date of incident');
      timeline.add(TimelineEvent(
        date: first.filedAt,
        title: 'First complaint filed',
        detail:
            '${first.id} — ${first.victimName}, ${first.district}. Reported loss ${formatInr(first.amountLost)}.',
        citations: [if (firstCite != null) firstCite],
      ));
      final lastCite = findLine(last.primaryFile.id, 'Date of incident');
      timeline.add(TimelineEvent(
        date: last.filedAt,
        title: 'Latest complaint filed',
        detail:
            '${last.id} — ${last.victimName}, ${last.district}. Reported loss ${formatInr(last.amountLost)}.',
        citations: [if (lastCite != null) lastCite],
      ));

      final netAccounts = network.accounts.map((a) => a.account).toSet();
      final credits = rows.where((r) => netAccounts.contains(r.to)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      if (credits.isNotEmpty) {
        final c = credits.first;
        timeline.add(TimelineEvent(
          date: c.date,
          title: 'First ledger credit to a flagged account',
          detail:
              '${formatInr(c.amount)} credited to account ${c.to} (${c.txnId}).',
          citations: [citeLedgerRow(c)],
        ));
      }
      final debits = rows.where((r) => netAccounts.contains(r.from)).toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
      if (debits.isNotEmpty) {
        final d = debits.first;
        timeline.add(TimelineEvent(
          date: d.date,
          title: 'Largest onward transfer',
          detail:
              '${formatInr(d.amount)} sent from account ${d.from} to ${d.to} (${d.txnId}).',
          citations: [citeLedgerRow(d)],
        ));
      }
    }
    timeline.sort((a, b) => a.date.compareTo(b.date));

    return WeaveResult(
      networkId: network.id,
      claims: claims,
      timeline: timeline,
      corrections: corrections,
      rejectedDrafts: rejectedDrafts,
    );
  }
}
