import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';

String _kindLabel(String? kind) {
  switch (kind) {
    case 'link_phone':
      return 'Link · phone';
    case 'link_upi':
      return 'Link · UPI ID';
    case 'link_account':
      return 'Link · account';
    case 'link_wallet':
      return 'Link · wallet';
    case 'link_domain':
      return 'Link · website';
    case 'link_ip':
      return 'Link · IP address';
    case 'money_flow':
      return 'Money flow';
    default:
      return 'Claim';
  }
}

class CasePage extends StatelessWidget {
  final AppState state;
  const CasePage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.linked) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: EmptyState(
              icon: Icons.description_outlined,
              title: 'No case file yet',
              body: 'Link the complaints first. Each network then gets a case file with a timeline and cited claims, waiting for your approval.',
              action: FilledButton.icon(
                onPressed: () => state.link(),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(state.linking ? 'Linking…' : 'Link the cases'),
              ),
            ),
          ),
        ),
      );
    }

    final snap = state.snapshot!;
    final cases = mapOf(snap['cases']);
    final nets = listMaps(snap['networks']);
    final netIds = nets.map((n) => n['id'] as String).toList();
    final selectedId = netIds.contains(state.selectedNetworkId)
        ? state.selectedNetworkId
        : (netIds.isEmpty ? '' : netIds.first);
    final caseMap = mapOf(cases[selectedId]);
    final claims = listMaps(caseMap['claims']);
    final timeline = listMaps(caseMap['timeline']);
    final corrections = listMaps(caseMap['corrections']);
    final approved = claims.where((c) => c['status'] == 'approved').length;
    final rejected = claims.where((c) => c['status'] == 'rejected').length;
    final verified = claims.where((c) => c['verified'] == true).length;
    final color = networkColor(selectedId, snap);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(
                      'Case file',
                      subtitle: 'Each claim cites the evidence line it rests on. Enter your name, approve or reject claims, then export the case file.',
                      trailing: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Pill(
                            text: '$verified of ${claims.length} claims verified',
                            color: verified == claims.length ? AppColors.green : AppColors.amber,
                            icon: verified == claims.length ? Icons.verified_rounded : Icons.hourglass_bottom_rounded,
                            fontSize: 10.5,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < nets.length; i++)
                          _NetTab(
                            network: nets[i],
                            index: i,
                            selected: nets[i]['id'] == selectedId,
                            onTap: () => state.selectNetwork(nets[i]['id'] as String),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: const EdgeInsets.all(18),
                borderColor: (approved > 0 ? AppColors.green : AppColors.amber).withValues(alpha: 0.32),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 620;
                    final gateIcon = Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.cyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.zero,
                      ),
                      child: const Icon(Icons.how_to_reg_outlined, size: 19, color: AppColors.cyan),
                    );
                    final nameField = TextField(
                      controller: state.investigatorName,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: 'Investigator name',
                        hintText: 'e.g. Inspector Rao',
                      ),
                    );
                    final statusText = Text(
                      approved + rejected == 0
                          ? 'No claim reviewed yet. Approving needs your name; it is written to the claim and the custody log.'
                          : '$approved approved · $rejected rejected · ${claims.length - approved - rejected} waiting',
                      style: const TextStyle(fontSize: 12.2, color: AppColors.muted, height: 1.4),
                    );
                    final exportNote = Text(
                      state.lastExportNote ??
                          'Export unlocks after one claim is approved. The file lists every claim, its citations, file hashes and the custody log.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: state.lastExportNote != null ? AppColors.green : AppColors.muted,
                      ),
                    );
                    final exportButton = FilledButton.icon(
                      onPressed: state.exporting
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              if (approved == 0) {
                                messenger.showSnackBar(const SnackBar(
                                  content: Text('Approve at least one claim before exporting the case file.'),
                                ));
                                return;
                              }
                              final err = await state.exportSelected();
                              if (err != null) {
                                messenger.showSnackBar(SnackBar(content: Text(err)));
                              } else {
                                messenger.showSnackBar(SnackBar(
                                  content: Text('Exported ${state.lastExportName} for $selectedId.'),
                                ));
                              }
                            },
                      icon: state.exporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.bg),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: Text(state.exporting ? 'Exporting…' : 'Export case file'),
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              gateIcon,
                              const SizedBox(width: 10),
                              const Text('Human gate',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          nameField,
                          const SizedBox(height: 10),
                          statusText,
                          const SizedBox(height: 12),
                          exportNote,
                          const SizedBox(height: 10),
                          Align(alignment: Alignment.centerLeft, child: exportButton),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            gateIcon,
                            const SizedBox(width: 10),
                            const Text('Human gate',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                            const SizedBox(width: 12),
                            SizedBox(width: 250, child: nameField),
                            const SizedBox(width: 12),
                            Expanded(child: statusText),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: exportNote),
                            const SizedBox(width: 12),
                            exportButton,
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (corrections.isNotEmpty) ...[
                const SizedBox(height: 14),
                Panel(
                  padding: const EdgeInsets.all(18),
                  borderColor: AppColors.amber.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionTitle(
                        'Self-correction log',
                        subtitle: 'The verifier rejected a draft citation that did not support its claim. The scripted agent found the right line and passed on retry.',
                      ),
                      const SizedBox(height: 10),
                      for (final c in corrections)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Pill(text: '${c['claimId']}', color: AppColors.amber, filled: false, fontSize: 10.5),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Rejected: ${c['rejectedBecause']}',
                                        style: const TextStyle(fontSize: 12.2, color: AppColors.red, height: 1.4)),
                                    const SizedBox(height: 3),
                                    Text('Fix: ${c['fix']}',
                                        style: const TextStyle(fontSize: 12.2, color: AppColors.green, height: 1.4)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SectionTitle(
                'Claims · ${claims.length}',
                subtitle: 'Every claim passed the verifier against its cited lines. A claim becomes part of the exported case file only after you approve it.',
              ),
              const SizedBox(height: 10),
              for (final claim in claims)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ClaimCard(state: state, claim: claim, color: color),
                ),
              const SizedBox(height: 4),
              Panel(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle(
                      'Timeline',
                      subtitle: 'Key dates from the complaints and the ledger. Each event cites its source line.',
                    ),
                    const SizedBox(height: 10),
                    if (timeline.isEmpty)
                      const Text('No timeline events.', style: TextStyle(color: AppColors.muted, fontSize: 13))
                    else
                      for (final e in timeline)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 88,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text('${e['date']}', style: mono(size: 11.8, color: color)),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${e['title']}',
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text('${e['detail']}',
                                        style: const TextStyle(
                                            fontSize: 12.5, color: AppColors.muted, height: 1.45)),
                                    if (listMaps(e['citations']).isNotEmpty) ...[
                                      const SizedBox(height: 7),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          for (final c in listMaps(e['citations']))
                                            CitationChip(citation: c, state: state),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NetTab extends StatelessWidget {
  final Map<String, dynamic> network;
  final int index;
  final bool selected;
  final VoidCallback onTap;

  const _NetTab({
    required this.network,
    required this.index,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = kNetworkColors[index % kNetworkColors.length];
    final letter = String.fromCharCode(65 + index);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.11) : AppColors.panelHi.withValues(alpha: 0.45),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.65) : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  ),
                  const SizedBox(width: 7),
                  Text('Network $letter',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
                  const SizedBox(width: 8),
                  Text('${network['size']} complaints',
                      style: const TextStyle(fontSize: 11, color: AppColors.faint)),
                ],
              ),
              const SizedBox(height: 3),
              Text('${network['name']}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClaimCard extends StatelessWidget {
  final AppState state;
  final Map<String, dynamic> claim;
  final Color color;

  const _ClaimCard({required this.state, required this.claim, required this.color});

  @override
  Widget build(BuildContext context) {
    final status = '${claim['status'] ?? 'proposed'}';
    final verified = claim['verified'] == true;
    final citations = listMaps(claim['citations']);
    final id = '${claim['id']}';
    final statusColor = status == 'approved'
        ? AppColors.green
        : status == 'rejected'
            ? AppColors.red
            : AppColors.amber;

    return Panel(
      padding: const EdgeInsets.all(18),
      borderColor: status == 'approved' ? AppColors.green.withValues(alpha: 0.35) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(text: id, color: color, filled: false, fontSize: 11),
              Pill(text: _kindLabel(claim['kind'] as String?), color: AppColors.slate, fontSize: 10.5),
              verified
                  ? const Pill(text: 'Verified', color: AppColors.green, icon: Icons.check_circle_outline_rounded, fontSize: 10.5)
                  : const Pill(text: 'Not verified', color: AppColors.red, icon: Icons.error_outline_rounded, fontSize: 10.5),
              Pill(
                text: status == 'approved'
                    ? 'Approved'
                    : status == 'rejected'
                        ? 'Rejected'
                        : 'Proposed',
                color: statusColor,
                icon: status == 'approved'
                    ? Icons.verified_user_rounded
                    : status == 'rejected'
                        ? Icons.block_rounded
                        : Icons.pending_outlined,
                fontSize: 10.5,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('${claim['text']}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.45)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in citations) CitationChip(citation: c, state: state),
            ],
          ),
          if (claim['approvedBy'] != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(status == 'approved' ? Icons.verified_user_rounded : Icons.block_rounded,
                    size: 15, color: statusColor),
                const SizedBox(width: 6),
                Text(
                  '${status == 'approved' ? 'Approved' : 'Rejected'} by ${claim['approvedBy']} · ${fmtTime(claim['approvedAt'] as String?)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status != 'approved')
                Tooltip(
                  message: 'Records your name against this claim in the claim and the custody log.',
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: AppColors.bg,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onPressed: () => _decide(context, id, 'approved'),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Approve claim'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => _decide(context, id, 'rejected'),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: Text(status == 'rejected' ? 'Rejected' : 'Reject'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _decide(BuildContext context, String claimId, String status) async {
    final messenger = ScaffoldMessenger.of(context);
    final err = await state.decide(claimId, status);
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
    } else {
      final name = state.investigatorName.text.trim();
      messenger.showSnackBar(SnackBar(
        content: Text('Claim $claimId ${status == 'approved' ? 'approved' : 'rejected'} by $name. Logged in custody.'),
      ));
    }
  }
}
