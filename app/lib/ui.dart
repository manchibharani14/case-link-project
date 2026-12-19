import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:syndicate_core/syndicate_core.dart' as core;

import 'app_state.dart';
import 'theme.dart';

List<Map<String, dynamic>> listMaps(dynamic value) {
  if (value is List) {
    return value.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }
  return const [];
}

Map<String, dynamic> mapOf(dynamic value) {
  if (value is Map) return value.cast<String, dynamic>();
  return const {};
}

String fmtInr(num value) => core.formatInr(value.round());

String fmtTime(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}-${two(d.month)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String shortHashOf(String? hash, [int n = 10]) {
  if (hash == null || hash.isEmpty) return '';
  if (hash.length <= n) return hash;
  return '${hash.substring(0, n)}…';
}

/// A flat bordered panel. Sharp corners, no shadow, no gradient.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Gradient? gradient;
  final double radius;

  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderColor,
    this.gradient,
    this.radius = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.zero,
        border: Border.all(color: borderColor ?? AppColors.border, width: 1),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool filled;
  final double fontSize;

  const Pill({
    super.key,
    required this.text,
    required this.color,
    this.icon,
    this.filled = true,
    this.fontSize = 11.5,
  });

  @override
  Widget build(BuildContext context) {
    final fg = filled ? AppColors.bg : AppColors.text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? AppColors.text : Colors.transparent,
        borderRadius: BorderRadius.zero,
        border: Border.all(color: AppColors.text),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: GoogleFonts.jetBrainsMono(
              color: fg,
              fontSize: fontSize - 0.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: display(size: 23, weight: FontWeight.w700, height: 1.15)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!,
              style: const TextStyle(
                  fontSize: 13, color: AppColors.muted, height: 1.5)),
        ],
      ],
    );
    if (trailing == null) return heading;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [heading, const SizedBox(height: 10), trailing!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: heading),
            const SizedBox(width: 16),
            trailing!,
          ],
        );
      },
    );
  }
}

/// A clickable citation: file, line and short hash. Opens the source line.
class CitationChip extends StatelessWidget {
  final Map<String, dynamic> citation;
  final AppState state;
  final Color? color;

  const CitationChip({
    super.key,
    required this.citation,
    required this.state,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.text;
    final fileId = '${citation['fileId']}';
    final line = citation['line'];
    final hash = shortHashOf(citation['fileSha256'] as String?);
    final quote = '${citation['quote'] ?? ''}';
    return Tooltip(
      message: '$quote\n\nOpen source line and file hash',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.zero,
          onTap: () => showEvidenceDialog(context, state, citation),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.08),
              borderRadius: BorderRadius.zero,
              border: Border.all(color: c.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.code_rounded, size: 13, color: c),
                const SizedBox(width: 6),
                Text('$fileId · line $line', style: mono(size: 11.5, color: AppColors.text)),
                const SizedBox(width: 6),
                Text('#$hash', style: mono(size: 10.5, color: AppColors.faint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showEvidenceDialog(
  BuildContext context,
  AppState state,
  Map<String, dynamic> citation,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    builder: (_) => EvidenceDialog(state: state, citation: citation),
  );
}

/// Shows the cited evidence file with the cited line highlighted and the
/// full SHA-256 of the file.
class EvidenceDialog extends StatelessWidget {
  final AppState state;
  final Map<String, dynamic> citation;

  const EvidenceDialog({super.key, required this.state, required this.citation});

  @override
  Widget build(BuildContext context) {
    final fileId = '${citation['fileId']}';
    final lineNo = citation['line'] as int? ?? 0;
    final evidence = mapOf(mapOf(state.snapshot?['evidence'])[fileId]);
    final lines = (evidence['lines'] as List?)?.cast<String>() ?? const <String>[];
    final sha = '${citation['fileSha256'] ?? evidence['sha256'] ?? ''}';
    final complaint = '${citation['complaintId'] ?? ''}';

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.zero,
                    ),
                    child: const Icon(Icons.description_outlined, size: 19, color: AppColors.cyan),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(fileId, style: mono(size: 14.5, weight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          'Evidence source${complaint.isNotEmpty ? ' · complaint $complaint' : ''} · line $lineNo of ${lines.length}',
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.panelHi,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.fingerprint_rounded, size: 18, color: AppColors.green),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('SHA-256 of the whole file (manifest)',
                              style: TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          SelectableText(sha, style: mono(size: 11.5, color: AppColors.text)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Flexible(
              child: Scrollbar(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < lines.length; i++)
                        _lineRow(i + 1, lines[i], i + 1 == lineNo),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'The highlighted line is the source of this citation. The file hash is recorded when the file is loaded and re-checked by "Verify custody".',
                      style: TextStyle(fontSize: 11.8, color: AppColors.muted, height: 1.4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineRow(int number, String text, bool highlighted) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      decoration: highlighted
          ? BoxDecoration(
              color: AppColors.cyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.zero,
              border: const Border(left: BorderSide(color: AppColors.cyan, width: 3)),
            )
          : null,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '$number',
              textAlign: TextAlign.right,
              style: mono(
                size: 11.5,
                color: highlighted ? AppColors.cyan : AppColors.faint,
                weight: highlighted ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: SelectableText(
              text.isEmpty ? ' ' : text,
              style: mono(
                size: 12.5,
                color: highlighted ? AppColors.text : AppColors.muted,
                weight: highlighted ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (highlighted) ...[
            const SizedBox(width: 8),
            const Pill(text: 'CITED LINE', color: AppColors.cyan, fontSize: 9.5),
          ],
        ],
      ),
    );
  }
}

/// Dashed rounded border used for leads that are not merged.
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  DashedBorderPainter({
    required this.color,
    this.radius = 0,
    this.dash = 6,
    this.gap = 4,
    this.strokeWidth = 1.2,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final rect = Offset.zero & size;
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = distance + dash;
        canvas.drawPath(
          metric.extractPath(distance, end > metric.length ? metric.length : end),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class DashedBorder extends StatelessWidget {
  final Widget child;
  final Color color;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? fill;

  const DashedBorder({
    super.key,
    required this.child,
    required this.color,
    this.radius = 0,
    this.padding = const EdgeInsets.all(18),
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: DashedBorderPainter(color: color, radius: radius),
      child: Container(
        decoration: BoxDecoration(
          color: fill ?? AppColors.panel.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(radius),
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Small empty-state panel with a call to action.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.cyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.zero,
            ),
            child: Icon(icon, color: AppColors.cyan, size: 26),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
