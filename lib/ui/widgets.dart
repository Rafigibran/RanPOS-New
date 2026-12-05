import 'package:flutter/material.dart';
import '../core/l10n.dart';
import '../core/money.dart';
import '../core/plain_text.dart';
import '../data/auth_service.dart';
import 'theme.dart';

/// A frosted glass card: the gradient backdrop is blurred behind
/// a translucent fill with a bright rim and a soft shadow. This
/// is the one card style for the whole app, in both modes.
class RanCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const RanCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: glassBlur,
        child: Container(
          decoration: RanTheme.glassDecoration(context),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(20),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.icon,
  });
  @override
  Widget build(BuildContext context) {
    // Base status colours are tuned for light glass. On dark
    // glass the lighter variants keep small chip text readable.
    final resolved = color == RanTheme.green
        ? RanTheme.successOf(context)
        : color == RanTheme.amber
        ? RanTheme.warningOf(context)
        : color == Colors.red
        ? RanTheme.dangerOf(context)
        : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: resolved),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: resolved,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

Color orderStatusColor(String s) {
  switch (s) {
    case 'ready':
      return RanTheme.green;
    case 'completed':
      return RanTheme.blue;
    case 'cancelled':
      return Colors.red;
    default:
      return RanTheme.amber;
  }
}

IconData orderStatusIcon(String s) {
  switch (s) {
    case 'ready':
      return Icons.check_circle;
    case 'completed':
      return Icons.done_all;
    case 'cancelled':
      return Icons.cancel;
    default:
      return Icons.soup_kitchen;
  }
}

String orderStatusKey(String s) {
  switch (s) {
    case 'in_progress':
      return 'inProgress';
    case 'ready':
      return 'ready';
    case 'completed':
      return 'completed';
    default:
      return 'cancelled';
  }
}

Color paymentStatusColor(String s) {
  switch (s) {
    case 'paid':
      return RanTheme.green;
    case 'refunded':
      return Colors.red;
    default:
      return RanTheme.amber;
  }
}

String paymentStatusKey(String s) {
  switch (s) {
    case 'paid':
      return 'paid';
    case 'partially_paid':
      return 'partiallyPaid';
    case 'refunded':
      return 'refunded';
    default:
      return 'unpaid';
  }
}

/// Shows the order status chip and the payment status chip together.
/// A cancelled order always shows its cancelled status, never a payment
/// status that would hide it.
class OrderStatusChips extends StatelessWidget {
  final String lang;
  final Map<String, dynamic> order;
  final WrapAlignment alignment;
  const OrderStatusChips({
    super.key,
    required this.lang,
    required this.order,
    this.alignment = WrapAlignment.end,
  });
  @override
  Widget build(BuildContext context) {
    final orderStatus = order['order_status'] as String? ?? 'in_progress';
    final paymentStatus = order['payment_status'] as String? ?? 'unpaid';
    return Wrap(
      alignment: alignment,
      spacing: 6,
      runSpacing: 6,
      children: [
        StatusChip(
          label: L.t(lang, orderStatusKey(orderStatus)),
          color: orderStatusColor(orderStatus),
          icon: orderStatusIcon(orderStatus),
        ),
        StatusChip(
          label: L.t(lang, paymentStatusKey(paymentStatus)),
          color: paymentStatusColor(paymentStatus),
          icon: Icons.payment,
        ),
      ],
    );
  }
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts[1].characters.first)
      .toUpperCase();
}

class DishThumb extends StatelessWidget {
  final String name;
  final double size;
  const DishThumb({super.key, required this.name, this.size = 64});
  @override
  Widget build(BuildContext context) {
    final colors = [
      const Color(0xFFFFE8E0),
      const Color(0xFFFFF1D6),
      const Color(0xFFE4F3E8),
      const Color(0xFFE3ECFF),
    ];
    final idx = name.isEmpty ? 0 : name.codeUnitAt(0) % colors.length;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors[idx],
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.restaurant, color: RanTheme.accent, size: 28),
    );
  }
}

class MoneyText extends StatelessWidget {
  final int minor;
  final String code;
  final String symbol;
  final TextStyle? style;
  final TextOverflow? overflow;
  const MoneyText(
    this.minor, {
    super.key,
    required this.code,
    required this.symbol,
    this.style,
    this.overflow,
  });
  @override
  Widget build(BuildContext context) {
    return Text(
      formatMoney(minor, code, symbol),
      maxLines: overflow == null ? null : 1,
      overflow: overflow,
      style:
          style ?? const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String title;
  final String hint;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({
    super.key,
    required this.title,
    required this.hint,
    this.actionLabel,
    this.onAction,
  });
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 48,
              color: RanTheme.mutedOf(context),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: TextStyle(color: RanTheme.mutedOf(context)),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              ElevatedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Show a plain-language message. Technical errors are cleaned
/// before they reach the user.
void showPlainMessage(BuildContext context, Object error) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(cleanUserMessage(error))));
}

/// Confirm a destructive action. Returns true only when the user
/// taps the confirm button.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Hapus',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Ask an Owner or Manager to approve with their PIN. Returns the
/// approver name, or null when approval is declined or the PIN is
/// wrong. The approver name is a name only, never a typed-in claim.
/// When no Owner or Manager has a PIN set, approval protection
/// was never turned on and the owner approves at once.
Future<String?> requestApproval(
  BuildContext context, {
  required String reason,
}) async {
  // No approver PIN configured anywhere means approval
  // protection was never turned on: the owner approves at once.
  final hasPin = await AuthService().hasApproverPin();
  if (!context.mounted) return null;
  if (!hasPin) {
    return 'Pemilik';
  }
  final pin = TextEditingController();
  var wrong = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: const Text('Persetujuan pemilik'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(reason),
            const SizedBox(height: 12),
            TextField(
              controller: pin,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'PIN Owner atau Manager',
                counterText: '',
              ),
            ),
            if (wrong)
              Text(
                'PIN salah. Periksa lagi, lalu coba sekali lagi.',
                style: TextStyle(
                  color: RanTheme.dangerOf(context),
                  fontSize: 12,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = await AuthService().verifyApproverPin(
                pin.text.trim(),
              );
              if (!ctx.mounted) return;
              if (name == null) {
                setDlg(() => wrong = true);
                return;
              }
              _lastApprover = name;
              Navigator.pop(ctx, true);
            },
            child: const Text('Setujui'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  final name = _lastApprover;
  _lastApprover = null;
  return name;
}

String? _lastApprover;

/// Combined helper: ask for approval and return the approver name.
Future<String?> askApproval(BuildContext context, String reason) =>
    requestApproval(context, reason: reason);
