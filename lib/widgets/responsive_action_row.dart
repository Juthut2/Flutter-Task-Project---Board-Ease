import 'package:material_ui/material_ui.dart';

/// Lays out related action buttons in a row when there is room, and stacks
/// them full width when the available space is too tight.
///
/// This keeps long labels such as "Submit payment" and "Requests (12)" on a
/// single line on narrow phones instead of wrapping into a taller button.
class ResponsiveActionRow extends StatelessWidget {
  const ResponsiveActionRow({
    super.key,
    required this.children,
    this.spacing = 10,
    this.breakpoint = 400,
  });

  final List<Widget> children;
  final double spacing;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var index = 0; index < children.length; index++) ...<Widget>[
                if (index > 0) SizedBox(height: spacing),
                children[index],
              ],
            ],
          );
        }
        return Row(
          children: <Widget>[
            for (var index = 0; index < children.length; index++) ...<Widget>[
              if (index > 0) SizedBox(width: spacing),
              Expanded(child: children[index]),
            ],
          ],
        );
      },
    );
  }
}
