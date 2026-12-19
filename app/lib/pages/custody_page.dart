import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';

Color _actionColor(String? action) {
  switch (action) {
    case 'dataset.loaded':
      return AppColors.slate;
    case 'analysis.linked':
      return AppColors.cyan;
    case 'claim.approved':
      return AppColors.green;
    case 'claim.rejected':
      return AppColors.red;
    case 'custody.verify':
      return AppColors.violet;
    case 'case.exported':
      return AppColors.amber;
    default:
      return AppColors.slate;
  }
}

class CustodyPage extends StatefulWidget {
  final AppState state;
  const CustodyPage({super.key, required this.state});

  @override
  State<CustodyPage> createState() => _CustodyPageState();
}

class _CustodyPageState extends State<CustodyPage> {
  final ScrollController _manifestController = ScrollController();

  @override
  void dispose() {
    _manifestController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.state.snapshot!;
    final custody = mapOf(snap['custody']);
    final hasReport = custody['report'] != null;
    final report = mapOf(custody['report']);
    final entries = listMaps(custody['entries']);
    final files = listMaps(custody['files']);
    final ok = report['ok'] == true;
    final issues = ((report['issues'] as List?) ?? const []).cast<String>();
    final state = widget.state;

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.green.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.zero,
                          ),
                          child: const Icon(Icons.verified_user_outlined, size: 22, color: AppColors.green),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: SectionTitle(
                            'Verify custody',
                            subtitle: 'Recomputes the SHA-256 hash of every evidence file and checks the hash chain of the custody log. A changed file or an edited log entry is detected.',
                          ),
                        ),
                        const SizedBox(width: 14),
                        FilledButton.icon(
                          onPressed: state.verifying
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  final err = await state.verifyCustody();
                                  if (err != null) {
                                    messenger.showSnackBar(SnackBar(content: Text(err)));
                                  } else {
                                    final updated = mapOf(mapOf(state.snapshot?['custody'])['report']);
                                    messenger.showSnackBar(SnackBar(
                                      content: Text(updated['ok'] == true
                                          ? 'Custody verified: ${updated['filesChecked']} files and ${updated['entriesChecked']} log entries match.'
                                          : 'Custody check failed: ${(updated['issues'] as List?)?.first ?? 'see issues'}'),
                                    ));
                                  }
                                },
                          icon: state.verifying
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.bg),
                                )
                              : const Icon(Icons.fingerprint_rounded, size: 18),
                          label: Text(state.verifying ? 'Verifying…' : 'Verify custody'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (!hasReport)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.panelHi,
                          borderRadius: BorderRadius.zero,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 17, color: AppColors.muted),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Not checked in this session yet. Each file is hashed when loaded; press "Verify custody" to re-hash the files and walk the log chain.',
                                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: (ok ? AppColors.green : AppColors.red).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.zero,
                          border: Border.all(color: (ok ? AppColors.green : AppColors.red).withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              ok ? Icons.verified_rounded : Icons.gpp_bad_rounded,
                              size: 20,
                              color: ok ? AppColors.green : AppColors.red,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ok ? 'Custody verified' : 'Custody check failed',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: ok ? AppColors.green : AppColors.red,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${report['filesChecked'] ?? 0} evidence files re-hashed · ${report['entriesChecked'] ?? 0} custody log entries checked · ${issues.length} issues · checked ${fmtTime(report['checkedAt'] as String?)}',
                                    style: const TextStyle(fontSize: 12.3, color: AppColors.muted, height: 1.45),
                                  ),
                                  if (!ok)
                                    for (final issue in issues)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text('• $issue',
                                            style: const TextStyle(fontSize: 12.2, color: AppColors.red, height: 1.4)),
                                      ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    const Text(
                      'The export lists file hashes to help prepare a certificate. It is not a certificate: under section 63(4) of the Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification.',
                      style: TextStyle(fontSize: 11.8, color: AppColors.faint, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(
                      'Evidence manifest · ${files.length} files',
                      subtitle: 'SHA-256 over the UTF-8 bytes of each file, recorded when the dataset is loaded. ${snap['dataset'] is Map ? 'Dataset: ${mapOf(snap['dataset'])['title']}' : ''}',
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.bgSoft,
                        borderRadius: BorderRadius.zero,
                      ),
                      child: const Row(
                        children: [
                          Expanded(flex: 3, child: Text('FILE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.faint, letterSpacing: 0.6))),
                          SizedBox(width: 46, child: Text('LINES', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.faint, letterSpacing: 0.6))),
                          SizedBox(width: 66, child: Text('BYTES', textAlign: TextAlign.right, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.faint, letterSpacing: 0.6))),
                          SizedBox(width: 16),
                          Expanded(flex: 5, child: Text('SHA-256', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.faint, letterSpacing: 0.6))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 290,
                      child: Scrollbar(
                        controller: _manifestController,
                        thumbVisibility: true,
                        child: ListView.builder(
                          controller: _manifestController,
                          itemCount: files.length,
                          itemBuilder: (context, i) {
                            final f = files[i];
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: const BoxDecoration(
                                border: Border(bottom: BorderSide(color: AppColors.border, width: 0.5)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text('${f['id']}', style: mono(size: 12, weight: FontWeight.w600)),
                                  ),
                                  SizedBox(
                                    width: 46,
                                    child: Text('${f['lines']}', style: mono(size: 11.5, color: AppColors.muted)),
                                  ),
                                  SizedBox(
                                    width: 66,
                                    child: Text('${f['bytes']}', textAlign: TextAlign.right, style: mono(size: 11.5, color: AppColors.muted)),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    flex: 5,
                                    child: Tooltip(
                                      message: '${f['sha256']}',
                                      child: Text(
                                        '${f['sha256']}',
                                        style: mono(size: 10.3, color: AppColors.green.withValues(alpha: 0.85)),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle(
                      'Custody log',
                      subtitle: 'Append-only. Each entry carries the previous hash, its own hash, the actor and the time.',
                    ),
                    const SizedBox(height: 12),
                    for (final e in entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _actionColor(e['action'] as String?).withValues(alpha: 0.12),
                                border: Border.all(color: _actionColor(e['action'] as String?).withValues(alpha: 0.4)),
                              ),
                              child: Text('${e['seq']}',
                                  style: mono(
                                      size: 10.5,
                                      color: _actionColor(e['action'] as String?),
                                      weight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Pill(
                                        text: '${e['action']}',
                                        color: _actionColor(e['action'] as String?),
                                        fontSize: 10.5,
                                      ),
                                      Text('by ${e['actor']}',
                                          style: const TextStyle(
                                              fontSize: 12.2, fontWeight: FontWeight.w600)),
                                      Text(fmtTime(e['at'] as String?),
                                          style: mono(size: 11, color: AppColors.faint)),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('${e['detail']}',
                                      style: const TextStyle(
                                          fontSize: 12.4, color: AppColors.muted, height: 1.45)),
                                  const SizedBox(height: 4),
                                  Tooltip(
                                    message: '${e['hash']}',
                                    child: Text(
                                      'hash ${shortHashOf(e['hash'] as String?, 18)}',
                                      style: mono(size: 10.5, color: AppColors.faint),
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
            ],
          ),
        ),
      ),
    );
  }
}
