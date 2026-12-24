import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_button.dart';
import 'package:plugai/core/ui/plug_inputs.dart';
import 'package:plugai/core/ui/plug_section.dart';

class PlugSelectResult<T> {
  const PlugSelectResult(this.value);
  final T value;
}

class PlugSheetAction {
  const PlugSheetAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });

  final String label;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool destructive;
}

/// Opens a unified soft-rounded bottom sheet with a sleek drag handle.
Future<T?> showPlugSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final c = ctx.colors;
      return Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: c.borderSubtle, width: 1)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Flexible(child: builder(ctx)),
          ],
        ),
      );
    },
  );
}

/// Replaces PopupMenuButton & stock action sheets with a thumb-friendly bottom sheet.
Future<void> showPlugActionSheet(
  BuildContext context, {
  String? title,
  String? subtitle,
  required List<PlugSheetAction> actions,
}) {
  return showPlugSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(ctx).textTheme.titleMedium),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.labelSmall,
                      ),
                  ],
                ),
              ),
            ],
            PlugSection(
              children: actions.map((a) {
                return PlugListRow(
                  title: a.label,
                  subtitle: a.subtitle,
                  leadingIcon: a.icon,
                  destructive: a.destructive,
                  onTap: () {
                    Navigator.pop(ctx);
                    a.onTap();
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Replaces stock AlertDialog for confirmations (Delete, Clear, Vision Guard, etc.).
Future<bool?> showPlugConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
  VoidCallback? onSecondaryTap,
  String? secondaryLabel,
}) {
  return showPlugSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: ctx.colors.textSecondary,
                  ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: PlugButton(
                    label: secondaryLabel ?? cancelLabel,
                    variant: PlugButtonVariant.secondary,
                    expand: true,
                    onPressed: () {
                      Navigator.pop(ctx, false);
                      onSecondaryTap?.call();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PlugButton(
                    label: confirmLabel,
                    variant: destructive
                        ? PlugButtonVariant.destructive
                        : PlugButtonVariant.primary,
                    expand: true,
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Replaces stock AlertDialog with TextField (Rename Chat, Edit & Branch, IDR Rate).
Future<String?> showPlugPromptSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String initialValue = '',
  String? hint,
  String? prefixText,
  String confirmLabel = 'Save',
  int minLines = 1,
  int maxLines = 1,
  TextInputType? keyboardType,
}) {
  final ctrl = TextEditingController(text: initialValue);
  return showPlugSheet<String>(
    context: context,
    builder: (ctx) {
      final inset = MediaQuery.viewInsetsOf(ctx).bottom;
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 6, 20, 18 + inset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: Theme.of(ctx).textTheme.bodySmall),
              ],
              const SizedBox(height: 14),
              PlugTextField(
                controller: ctrl,
                hint: hint,
                prefixText: prefixText,
                autofocus: true,
                minLines: minLines,
                maxLines: maxLines,
                keyboardType: keyboardType,
                onSubmitted: maxLines == 1
                    ? (val) => Navigator.pop(ctx, val.trim())
                    : null,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: PlugButton(
                      label: 'Cancel',
                      variant: PlugButtonVariant.secondary,
                      expand: true,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PlugButton(
                      label: confirmLabel,
                      expand: true,
                      onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<T?> showPlugSelectSheet<T>(
  BuildContext context, {
  required String title,
  required T selectedValue,
  required List<PlugSelectOption<T>> options,
}) async {
  final res = await showPlugSelectSheetResult<T>(
    context,
    title: title,
    selectedValue: selectedValue,
    options: options,
  );
  return res?.value;
}

/// Wrapped result allows selecting `null` options cleanly (e.g. "Use active chat model").
Future<PlugSelectResult<T>?> showPlugSelectSheetResult<T>(
  BuildContext context, {
  required String title,
  required T selectedValue,
  required List<PlugSelectOption<T>> options,
}) {
  return showPlugSheet<PlugSelectResult<T>>(
    context: context,
    builder: (ctx) {
      final c = ctx.colors;
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.65,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                  child: Text(title, style: Theme.of(ctx).textTheme.titleMedium),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: PlugSection(
                      children: options.map((opt) {
                        final isSelected = opt.value == selectedValue;
                        return PlugListRow(
                          title: opt.label,
                          subtitle: opt.subtitle,
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  size: 19,
                                  color: c.accentWarm,
                                )
                              : null,
                          onTap: () => Navigator.pop(
                            ctx,
                            PlugSelectResult<T>(opt.value),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
