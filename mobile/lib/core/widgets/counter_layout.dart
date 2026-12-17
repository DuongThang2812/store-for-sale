import 'package:flutter/material.dart';

/// Keep the reading order of an amount and its action on narrow counters.
bool needsStack(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 380 ||
    MediaQuery.textScalerOf(context).scale(16) > 20;

class CounterRow extends StatelessWidget {
  final List<Widget> children;
  const CounterRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    if (!needsStack(context)) return Row(children: children);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final child in children)
          if (child is Flexible)
            child.child
          else if (child is SizedBox && child.child == null)
            const SizedBox(height: 6)
          else
            child,
      ],
    );
  }
}

class StockTile extends StatelessWidget {
  final Widget title;
  final Widget subtitle;
  final Widget? trailing;
  final Widget? leading;
  const StockTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    if (!needsStack(context)) {
      return ListTile(
        title: title,
        subtitle: subtitle,
        leading: leading,
        trailing: trailing,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          subtitle,
          if (trailing != null) ...[const SizedBox(height: 8), trailing!],
        ],
      ),
    );
  }
}
