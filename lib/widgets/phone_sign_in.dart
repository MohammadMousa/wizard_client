import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/auth_service.dart';
import '../state/locale_service.dart';
import '../state/store_config_service.dart';
import '../utils/after_sign_in.dart';
import '../utils/countries.dart';
import '../utils/phone.dart';

/// Where a sign-in code can be sent. The customer is asked to choose only when
/// there is more than one.
enum SignInChannel {
  telegram('Telegram');

  final String label;
  const SignInChannel(this.label);
}

/// Sign-in by phone: the number, then the code.
class PhoneSignIn extends StatefulWidget {
  final List<SignInChannel> channels;

  /// Opens the bot's link; replaced in tests.
  final Future<bool> Function(Uri link)? openLink;

  const PhoneSignIn({super.key, required this.channels, this.openLink});

  @override
  State<PhoneSignIn> createState() => _PhoneSignInState();
}

class _PhoneSignInState extends State<PhoneSignIn> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  late SignInChannel _channel = widget.channels.first;
  late String _country = _startCountry();
  bool _busy = false;
  String? _error;

  /// The number the code step is for.
  String? _number;

  /// Kept only here: it is what ties the code to this device.
  String? _requestId;
  Uri? _botLink;

  static String _startCountry() {
    final code = countryOfCurrency(storeConfigService.storeCurrency);
    return code.isEmpty ? diallingCodes.keys.first : code;
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final link = _botLink;
    if (link == null) return;
    final open = widget.openLink ??
        (Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);
    try {
      await open(link);
    } catch (_) {
      // The "Open Telegram" button stays for another try.
    }
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final number = internationalNumber(_phone.text, diallingCodes[_country]!);
    if (number == null) {
      setState(() => _error = l10n.addressInvalidPhone);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final request = await context.read<ApiClient>().telegramStart(
          phone: number, language: localeService.locale.languageCode);
      if (!mounted) return;
      final link = request.codeSent ? null : request.botLink;
      setState(() {
        _number = number;
        _requestId = request.requestId;
        _botLink = link == null ? null : Uri.parse(link);
        _code.clear();
      });
      await _open();
    } on TelegramSignInException catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } catch (_) {
      if (mounted) setState(() => _error = l10n.tgErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final l10n = AppLocalizations.of(context)!;
    final requestId = _requestId;
    final code = _code.text.trim();
    if (_busy || requestId == null) return;
    if (code.length != 6 || int.tryParse(code) == null) {
      setState(() => _error = l10n.tgEnterSixDigits);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await authService.loginWithTelegram(
          context.read<ApiClient>(), requestId, code);
      if (mounted) continueAfterSignIn(context);
    } on TelegramSignInException catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e);
          if (e.mustStartAgain) _requestId = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = l10n.tgErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeNumber() => setState(() {
        _requestId = null;
        _botLink = null;
        _error = null;
      });

  String _message(TelegramSignInException e) {
    final l10n = AppLocalizations.of(context)!;
    return switch (e.code) {
      'PHONE_INVALID' => l10n.addressInvalidPhone,
      'TOO_MANY_REQUESTS' => l10n.tgErrTooManyRequests,
      'TELEGRAM_UNAVAILABLE' => l10n.tgErrUnavailable,
      'CODE_NOT_SENT' => l10n.tgErrNotSent,
      'CODE_WRONG' => e.attemptsLeft == null
          ? l10n.tgErrWrong
          : '${l10n.tgErrWrong} ${l10n.tgAttemptsLeft(e.attemptsLeft!)}',
      'TOO_MANY_ATTEMPTS' => l10n.tgErrTooManyAttempts,
      'CODE_EXPIRED' || 'REQUEST_NOT_FOUND' => l10n.tgErrExpired,
      'ACCOUNT_NOT_ALLOWED' => l10n.tgErrStaff,
      _ => l10n.tgErrGeneric,
    };
  }

  Widget _busyLabel(String text) => _busy
      ? const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2))
      : Text(text, style: const TextStyle(fontSize: 16));

  List<Widget> _numberStep(AppLocalizations l10n) {
    final lang = Localizations.localeOf(context).languageCode;
    return [
      if (widget.channels.length > 1) ...[
        SegmentedButton<SignInChannel>(
          segments: [
            for (final c in widget.channels)
              ButtonSegment(value: c, label: Text(c.label)),
          ],
          selected: {_channel},
          onSelectionChanged: (v) => setState(() => _channel = v.first),
        ),
        const SizedBox(height: 16),
      ],
      // A phone number reads left to right in both languages.
      Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          key: const ValueKey('phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendCode(),
          decoration: InputDecoration(
            labelText: l10n.authPhone,
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _country,
                  selectedItemBuilder: (_) => [
                    for (final e in diallingCodes.entries)
                      Center(child: Text(e.value)),
                  ],
                  items: [
                    for (final e in diallingCodes.entries)
                      DropdownMenuItem(
                          value: e.key,
                          child: Text(
                              '${countryName(e.key, lang)} ${e.value}')),
                  ],
                  onChanged: (v) => setState(() => _country = v!),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: _busy ? null : _sendCode,
        child: _busyLabel(l10n.tgSendCode),
      ),
    ];
  }

  List<Widget> _codeStep(AppLocalizations l10n) => [
        // The number keeps its order inside an Arabic sentence.
        Text(
            _botLink == null
                ? l10n.tgCodeSentTo('\u2066$_number\u2069', _channel.label)
                : l10n.tgFirstTime('\u2066$_number\u2069'),
            textAlign: TextAlign.center),
        if (_botLink != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _open,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(l10n.tgOpen),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('code'),
          controller: _code,
          autofocus: _botLink == null,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          textDirection: TextDirection.ltr,
          autofillHints: const [AutofillHints.oneTimeCode],
          style: const TextStyle(fontSize: 22, letterSpacing: 8),
          decoration:
              InputDecoration(labelText: l10n.tgCodeLabel, counterText: ''),
          onSubmitted: (_) => _verify(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style:
              FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : _verify,
          child: _busyLabel(l10n.tgVerify),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : _changeNumber,
          child: Text(l10n.tgChangeNumber),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...(_requestId == null ? _numberStep(l10n) : _codeStep(l10n)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.error)),
          ),
      ],
    );
  }
}
