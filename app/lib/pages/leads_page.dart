import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';

class LeadsPage extends StatelessWidget {
  final AppState state;
  const LeadsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.linked) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: EmptyState(
              icon: Icons.link_off_rounded,
              title: 'No dashed leads yet',
              body: 'Link the complaints first. Weak bridges and similar scripts are then flagged here as dashed leads. They are never merged automatically.',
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
    final leads = listMaps(snap['leads']);
    final summary = state.summary;
    final weak = summary['weakBridges'] as int? ?? 0;
    final script = summary['scriptLeads'] as int? ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                padding: const EdgeInsets.all(20),
                borderColor: AppColors.amber.withValues(alpha: 0.35),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.zero,
                      ),
                      child: const Icon(Icons.link_off_rounded, size: 21, color: AppColors.amber),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Dashed leads · not merged',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 5),
                          Text(
                            '$weak weak bridges and $script script matches found. A dashed lead is a possible link that the system does not merge on its own. '
                            'A weak bridge is one identifier shared by only 2 complaints. Script similarity is matching wording with no shared identifier. A person must confirm either one.',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (leads.isEmpty)
                const Panel(
                  padding: EdgeInsets.all(20),
                  child: Text('No dashed leads. Every complaint is either in a network or fully separate.',
                      style: TextStyle(color: AppColors.muted, fontSize: 13)),
                )
              else
                for (final lead in leads)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _LeadCard(state: state, lead: lead),
                  ),
              const SizedBox(height: 4),
              const Panel(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Why this matters: a shared identifier is a lead, not proof of guilt. Mule account holders may themselves be victims. '
                  'A dashed lead becomes a network only after a person checks the source lines and confirms it.',
                  style: TextStyle(fontSize: 12.2, color: AppColors.muted, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeadCard extends StatelessWidget {
  final AppState state;
  final Map<String, dynamic> lead;

  const _LeadCard({required this.state, required this.lead});

  @override
  Widget build(BuildContext context) {
    final kind = '${lead['kind']}';
    final isWeak = kind == 'weak_bridge';
    final color = isWeak ? AppColors.amber : AppColors.violet;
    final ids = ((lead['complaintIds'] as List?) ?? const []).cast<String>();
    final shared = listMaps(lead['shared']);
    final evidence = listMaps(lead['evidence']);
    final score = (lead['score'] as num?)?.toDouble() ?? 0;
    final snap = state.snapshot!;
    final networkOf = <String, String?>{};
    for (final c in listMaps(snap['complaints'])) {
      networkOf['${c['id']}'] = c['networkId'] as String?;
    }

    return DashedBorder(
      color: color.withValues(alpha: 0.7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(
                text: isWeak ? 'Weak bridge' : 'Script similarity',
                color: color,
                icon: isWeak ? Icons.link_rounded : Icons.text_snippet_outlined,
                fontSize: 10.5,
              ),
              Pill(text: '${lead['id']}', color: AppColors.slate, filled: false, fontSize: 10.5),
              for (final id in ids)
                Tooltip(
                  message: networkOf[id] == null
                      ? '$id · unlinked complaint'
                      : '$id · member of ${networkOf[id]}',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: (networkOf[id] == null ? AppColors.amber : AppColors.slate).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.zero,
                      border: Border.all(
                        color: (networkOf[id] == null ? AppColors.amber : AppColors.slate).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      networkOf[id] == null ? '$id (unlinked)' : '$id (${networkOf[id]})',
                      style: mono(
                        size: 11,
                        color: networkOf[id] == null ? AppColors.amber : AppColors.muted,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('${lead['title']}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3)),
          const SizedBox(height: 6),
          Text('${lead['explanation']}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5)),
          if (!isWeak && score > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Text similarity', style: TextStyle(fontSize: 11.5, color: AppColors.faint)),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.zero,
                    child: LinearProgressIndicator(
                      value: score.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: AppColors.border,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('${(score * 100).round()}%', style: mono(size: 11.5, color: color, weight: FontWeight.w700)),
                const SizedBox(width: 6),
                const Text('(threshold 45%)', style: TextStyle(fontSize: 10.5, color: AppColors.faint)),
              ],
            ),
          ],
          if (shared.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final s in shared)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.bgSoft,
                      borderRadius: BorderRadius.zero,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.tag_rounded, size: 13, color: typeColor(s['type'] as String?)),
                        const SizedBox(width: 6),
                        Text('${s['typeLabel']} ${s['display']}', style: mono(size: 11.5)),
                        const SizedBox(width: 7),
                        Text('in ${s['support']} complaints',
                            style: const TextStyle(fontSize: 10.5, color: AppColors.faint)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (evidence.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Source lines', style: TextStyle(fontSize: 11.5, color: AppColors.faint, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in evidence) CitationChip(citation: c, state: state),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
