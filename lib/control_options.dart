import 'package:flutter/material.dart';

/// The row supplies an accessible label; only the switch owns pointer feedback.
class ControlSwitch extends StatelessWidget {
  const ControlSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            Expanded(
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.bodyLarge,
                child: title,
              ),
            ),
            const SizedBox(width: 12),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    ),
  );
}

/// Checkbox focus, hover and press states stay on the checkbox rather than row.
class ControlCheckbox extends StatelessWidget {
  const ControlCheckbox({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.leading = false,
    this.dense = false,
    this.visualDensity,
    this.tristate = false,
  });
  final Widget title;
  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final EdgeInsetsGeometry contentPadding;
  final bool leading, dense, tristate;
  final VisualDensity? visualDensity;

  @override
  Widget build(BuildContext context) {
    final checkbox = Checkbox(
      value: value,
      tristate: tristate,
      onChanged: onChanged,
      visualDensity: visualDensity,
    );
    final label = Expanded(
      child: DefaultTextStyle.merge(
        style: dense
            ? Theme.of(context).textTheme.bodyMedium
            : Theme.of(context).textTheme.bodyLarge,
        child: title,
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: contentPadding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: dense ? 40 : 56),
          child: Row(
            children: leading
                ? [checkbox, const SizedBox(width: 8), label]
                : [label, const SizedBox(width: 12), checkbox],
          ),
        ),
      ),
    );
  }
}
