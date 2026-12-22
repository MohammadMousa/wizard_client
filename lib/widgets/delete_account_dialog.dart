import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../services/app_messenger.dart';
import '../state/auth_service.dart';
import '../state/order_flow_controller.dart';

/// Asks the signed-in customer to confirm erasing their account, then does
/// it and returns to the shop. The server erases the data at once and it
/// cannot be undone, so the warning says so plainly.
Future<void> showDeleteAccountDialog(
    BuildContext context, ApiClient api, OrderFlowController flow) async {
  final token = authService.token;
  if (token == null) return;
  var hasPassword = true;
  try {
    hasPassword = (await api.getProfile(token)).hasPassword;
  } catch (_) {}
  if (!context.mounted) return;
  final nav = Navigator.of(context);
  final deleted = await showDialog<bool>(
    context: context,
    builder: (_) => _DeleteAccountDialog(
        api: api, token: token, hasPassword: hasPassword),
  );
  if (deleted != true) return;
  flow.reset();
  await authService.expireSession(token);
  goHomeKeepingLanding(nav);
  final text = navigatorKey.currentContext == null
      ? null
      : AppLocalizations.of(navigatorKey.currentContext!)?.deleteAccountDone;
  if (text != null) {
    rootScaffoldMessengerKey.currentState
        ?.showSnackBar(SnackBar(content: Text(text)));
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  final ApiClient api;
  final String token;
  final bool hasPassword;
  const _DeleteAccountDialog(
      {required this.api, required this.token, required this.hasPassword});

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  String _reason(AppLocalizations l10n, Object e) {
    if (e is ProfileException) {
      switch (e.code) {
        case 'PASSWORD_WRONG':
        case 'PASSWORD_REQUIRED':
          return l10n.deleteAccountPasswordWrong;
        case 'OPEN_ORDERS':
          return l10n.deleteAccountOpenOrders;
        case 'CREDIT_BALANCE':
          return l10n.deleteAccountCredit;
        case 'NOT_A_CUSTOMER':
          return l10n.deleteAccountStaff;
      }
    }
    return l10n.deleteAccountFailed;
  }

  Future<void> _delete(AppLocalizations l10n) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.deleteAccount(widget.token,
          password: widget.hasPassword ? _password.text : null);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _reason(l10n, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.deleteAccountTitle),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.deleteAccountBody),
              if (widget.hasPassword) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration:
                      InputDecoration(labelText: l10n.deleteAccountPassword),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ]),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel)),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: _busy || (widget.hasPassword && _password.text.isEmpty)
              ? null
              : () => _delete(l10n),
          child: Text(l10n.deleteAccountConfirm),
        ),
      ],
    );
  }
}
