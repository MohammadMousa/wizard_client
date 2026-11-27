import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/auth_service.dart';
import '../utils/after_sign_in.dart';
import '../widgets/phone_sign_in.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  /// How many taps on the icon show the username and password form.
  static const _tapsForPassword = 5;

  /// Whether the server offers a code by phone; null while unknown.
  bool? _phoneOffered;
  bool _asking = true;
  bool _passwordShown = false;
  int _iconTaps = 0;
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _askServer();
  }

  Future<void> _askServer() async {
    setState(() => _asking = true);
    final offered = await context.read<ApiClient>().telegramSignInOffered();
    if (mounted) {
      setState(() {
        _phoneOffered = offered;
        _asking = false;
      });
    }
  }

  void _onIconTap() {
    if (++_iconTaps < _tapsForPassword) return;
    _iconTaps = 0;
    setState(() => _passwordShown = !_passwordShown);
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    if (_submitting) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = l10n.authRequiredError);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await authService.login(
        context.read<ApiClient>(),
        _username.text.trim(),
        _password.text,
      );
      if (mounted) continueAfterSignIn(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = loginFailureText(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Back to where the customer came from, or home when this is the only page
  /// (checkout replaces itself with this screen).
  void _close() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushNamedAndRemoveUntil(Routes.landing, (r) => false);
    }
  }

  /// The form is the main way in only where the server offers no code at all.
  bool get _showPassword =>
      _passwordShown || (!_asking && _phoneOffered == false);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: _close)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    key: const ValueKey('signInIcon'),
                    onTap: _onIconTap,
                    child: CircleAvatar(
                      radius: 40,
                      backgroundColor: scheme.primaryContainer,
                      child: Icon(
                          _showPassword
                              ? Icons.person_outline
                              : Icons.phone_outlined,
                          size: 40,
                          color: scheme.onPrimaryContainer),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.authLoginTitle,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 32),
                  if (_showPassword) ...[
                  Card(
                    elevation: 0,
                    color:
                        scheme.surface,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _username,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.username],
                              decoration: InputDecoration(
                                labelText: l10n.authUsername,
                                prefixIcon: const Icon(Icons.person_outline),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _password,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: l10n.authPassword,
                                prefixIcon: const Icon(Icons.key_outlined),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined),
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                ),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: scheme.errorContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                      color: scheme.onErrorContainer),
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: _submitting ? null : _submit,
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : Text(l10n.authLoginCta,
                                      style: const TextStyle(fontSize: 16)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => Navigator.of(context)
                        .pushReplacementNamed(Routes.register,
                            arguments: ModalRoute.of(context)
                                ?.settings
                                .arguments),
                    child: Text(l10n.authSwitchToRegister),
                  ),
                  ] else if (_asking)
                    const CircularProgressIndicator()
                  else if (_phoneOffered == true)
                    const PhoneSignIn(channels: [SignInChannel.telegram])
                  else ...[
                    Text(l10n.browseLoadError, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: _askServer, child: Text(l10n.browseRetry)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
