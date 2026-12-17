import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Uppercase section heading on the text line (20 from the screen edge).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {this.action, this.first = false, super.key});

  final String text;
  final Widget? action;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      kTextInset,
      first ? 0 : kSectionGap,
      action == null ? kTextInset : 0,
      8,
    ),
    child: SizedBox(
      height: action == null ? null : 36,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: context.lt.sectionLabelStyle,
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// Muted hint under a card, on the text line.
class SectionHint extends StatelessWidget {
  const SectionHint(this.text, {this.color, super.key});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(kTextInset, 8, kTextInset, 0),
    child: Text(
      text,
      style: TextStyle(
        color: color ?? context.lt.dim,
        fontSize: 12.5,
        height: 1.35,
      ),
    ),
  );
}

/// Big page title with an optional subtitle.
class PageHeader extends StatelessWidget {
  const PageHeader({required this.title, this.subtitle, super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kTextInset, 4, kTextInset, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: lt.ink,
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -.3,
            ),
          ),
          if (subtitle case final subtitle?) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: lt.dim, fontSize: 14)),
          ],
        ],
      ),
    );
  }
}

/// Square app mark: the blue key with the L from the LettTube icon.
class LettTubeMark extends StatelessWidget {
  const LettTubeMark({this.size = 28, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * .3);
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: const Color(0xFF4A88D6),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: size * .1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF7DBBFF), Color(0xFF5FA6FA)],
              ),
            ),
            child: Center(
              child: Text(
                'L',
                style: TextStyle(
                  color: const Color(0xFF16181C),
                  fontSize: size * .58,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
