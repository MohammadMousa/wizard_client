import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/user_profile.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/auth_service.dart';
import '../utils/avatar_image.dart';
import '../widgets/page_column.dart';
import '../widgets/user_avatar.dart';

/// The customer's own details and password.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _detailsKey = GlobalKey<FormState>();
  final _passwordKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  String _gender = '';
  String _birthDate = '';

  UserProfile? _saved; // null until loaded
  bool _started = false;
  int? _avatarId;
  bool _avatarBusy = false;
  bool _loadFailed = false;
  bool _saving = false;
  bool _changing = false;
  String? _detailsError;
  String? _passwordError;
  // Taken early: a save can finish after the customer has left the page.
  late final ScaffoldMessengerState _messenger;

  void _snack(String text) {
    if (!_messenger.mounted) return;
    _messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _messenger = ScaffoldMessenger.of(context);
    _load();
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _current, _next, _repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final token = authService.token;
    if (token == null) return;
    setState(() => _loadFailed = false);
    try {
      final profile = await context.read<ApiClient>().getProfile(token);
      if (token != authService.token) return;
      authService.applyProfile(profile);
      if (mounted) {
        setState(() {
          _avatarId = profile.avatarResourceId;
          _show(profile);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _show(UserProfile p) {
    _saved = p;
    _first.text = p.firstName ?? '';
    _last.text = p.lastName ?? '';
    _phone.text = p.phone ?? '';
    _email.text = p.email ?? '';
    _gender = p.gender ?? '';
    _birthDate = p.birthDate ?? '';
  }

  Future<void> _save() async {
    if (!_detailsKey.currentState!.validate()) return;
    final token = authService.token;
    final saved = _saved;
    if (token == null || saved == null) return;
    final l10n = AppLocalizations.of(context)!;
    final before = saved.toFields();
    final now = UserProfile(
      firstName: _first.text.trim(),
      lastName: _last.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      gender: _gender,
      birthDate: _birthDate,
    ).toFields();
    final changes = {
      for (final e in now.entries)
        if (e.value != before[e.key]) e.key: e.value,
    };
    if (changes.isEmpty) {
      _snack(l10n.profileSaved);
      return;
    }
    setState(() {
      _saving = true;
      _detailsError = null;
    });
    try {
      final profile =
          await context.read<ApiClient>().updateProfile(token, changes);
      if (token != authService.token) return;
      authService.applyProfile(profile);
      if (!mounted) return;
      setState(() => _show(profile));
      _snack(l10n.profileSaved);
    } on UnauthorizedException {
      if (mounted) setState(() => _detailsError = l10n.profileSessionEnded);
    } on ApiException catch (e) {
      // The server's text is English only; show our own.
      if (mounted) {
        final code = e is ProfileException ? e.code : null;
        final field = e is ProfileException ? e.field : null;
        setState(() => _detailsError = switch (code) {
              'EMAIL_TAKEN' => l10n.profileEmailTaken,
              'PHONE_TAKEN' => l10n.profilePhoneTaken,
              'PHONE_LOCKED' => l10n.profilePhoneLocked,
              'FIELD_INVALID' when field == 'phone' => l10n.addressInvalidPhone,
              'FIELD_INVALID' when field == 'email' => l10n.profileInvalidEmail,
              'FIELD_INVALID' => l10n.profileCheckDetails,
              _ => l10n.profileSaveFailed,
            });
      }
    } catch (_) {
      if (mounted) setState(() => _detailsError = l10n.profileSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    if (!_passwordKey.currentState!.validate()) return;
    final token = authService.token;
    if (token == null) return;
    final l10n = AppLocalizations.of(context)!;
    final api = context.read<ApiClient>();
    setState(() {
      _changing = true;
      _passwordError = null;
    });
    try {
      await api.changePassword(token, current: _current.text, next: _next.text);
      if (!mounted) return;
      _passwordKey.currentState!.reset();
      _current.clear();
      _next.clear();
      _repeat.clear();
      _snack(l10n.passwordChanged);
    } on UnauthorizedException {
      // Same status for both causes: see whether the session still works.
      var message = l10n.passwordCurrentWrong;
      try {
        await api.getProfile(token);
      } on UnauthorizedException {
        message = l10n.profileSessionEnded;
      } catch (_) {
        message = l10n.passwordChangeFailed;
      }
      if (mounted) setState(() => _passwordError = message);
    } catch (_) {
      if (mounted) setState(() => _passwordError = l10n.passwordChangeFailed);
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_birthDate) ?? DateTime(now.year - 25),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() =>
        _birthDate = '${picked.year}-${two(picked.month)}-${two(picked.day)}');
  }

  // Only phones and tablets can take a photo from inside the app; elsewhere
  // the file chooser is the one choice.
  static bool get _hasCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _editAvatar() async {
    final l10n = AppLocalizations.of(context)!;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        Widget option(String value, IconData icon, String label) => ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.of(ctx).pop(value),
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_hasCamera)
                option('camera', Icons.photo_camera_outlined, l10n.avatarCamera),
              option('gallery', Icons.photo_library_outlined,
                  l10n.avatarGallery),
              if (_avatarId != null)
                option('remove', Icons.delete_outline, l10n.avatarRemove),
            ],
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    await _applyAvatar(choice);
  }

  Future<void> _applyAvatar(String choice) async {
    final token = authService.token;
    if (token == null) return;
    final l10n = AppLocalizations.of(context)!;
    final api = context.read<ApiClient>();
    try {
      Uint8List? picture;
      if (choice != 'remove') {
        final file = await ImagePicker().pickImage(
            source: choice == 'camera'
                ? ImageSource.camera
                : ImageSource.gallery);
        if (file == null || !mounted) return;
        setState(() => _avatarBusy = true);
        picture = await prepareAvatar(await file.readAsBytes());
      } else {
        setState(() => _avatarBusy = true);
      }
      final profile = picture == null
          ? await api.deleteAvatar(token)
          : await api.uploadAvatar(token, picture);
      if (token != authService.token) return;
      authService.applyProfile(profile);
      // Only the picture: typed but unsaved details stay in the form.
      if (mounted) setState(() => _avatarId = profile.avatarResourceId);
    } on UnauthorizedException {
      _snack(l10n.profileSessionEnded);
    } catch (_) {
      // Includes a refused camera permission and a file that is no picture.
      _snack(l10n.avatarFailed);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Widget _avatar(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Tooltip(
        message: l10n.avatarChange,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _avatarBusy ? null : _editAvatar,
          child: Stack(
            alignment: Alignment.center,
            children: [
              UserAvatar(
                  radius: 48,
                  resourceId: _avatarId,
                  letter: (_saved?.firstName ?? '').isEmpty
                      ? null
                      : _saved!.firstName!.characters.first.toUpperCase(),
                  background: scheme.primaryContainer,
                  foreground: scheme.onPrimaryContainer),
              if (_avatarBusy) const CircularProgressIndicator(),
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: scheme.surface,
                  child: Icon(Icons.photo_camera_outlined,
                      size: 18, color: scheme.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, {Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        counterText: '',
        suffixIcon: suffix,
      );

  Widget _field(TextEditingController c, String label,
          {TextInputType? keyboard,
          int maxLength = 100,
          bool ltr = false,
          bool secret = false,
          bool locked = false,
          String? note,
          String? Function(String)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: keyboard,
          maxLength: maxLength,
          obscureText: secret,
          textDirection: ltr ? TextDirection.ltr : null,
          readOnly: locked,
          decoration: _decoration(label).copyWith(helperText: note),
          validator: validator == null ? null : (v) => validator(v ?? ''),
        ),
      );

  Widget _card(String title, GlobalKey<FormState> key, String? error,
          List<Widget> children) =>
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: key,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 14),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(error,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                ...children,
              ],
            ),
          ),
        ),
      );

  Widget _submit(String label, bool busy, VoidCallback onPressed) => SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : Text(label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.profileEditTitle)),
      body: SafeArea(
        child: _saved == null
            ? Center(
                child: _loadFailed
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.profileLoadFailed),
                          const SizedBox(height: 12),
                          FilledButton(
                              onPressed: _load, child: Text(l10n.browseRetry)),
                        ],
                      )
                    : const CircularProgressIndicator(),
              )
            // Not a ListView: both forms must stay built to validate.
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: PageColumn(
                  maxWidth: 560,
                  child: Column(
                    children: [
                      _avatar(l10n),
                      const SizedBox(height: 16),
                      _details(l10n),
                      if (_saved!.hasPassword) ...[
                        const SizedBox(height: 16),
                        _password(l10n),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _details(AppLocalizations l10n) =>
      _card(l10n.profileDetails, _detailsKey, _detailsError, [
        _field(_first, l10n.profileFirstName),
        _field(_last, l10n.profileLastName),
        _field(_phone, l10n.addressFieldPhone,
            keyboard: TextInputType.phone,
            maxLength: 30,
            ltr: true,
            locked: _saved!.phoneLocked,
            note: _saved!.phoneLocked ? l10n.profilePhoneLocked : null,
            validator: (v) => v.trim().isEmpty ||
                    RegExp(r'^\+?[0-9\s().\-]{6,30}$').hasMatch(v.trim())
                ? null
                : l10n.addressInvalidPhone),
        _field(_email, l10n.profileEmail,
            keyboard: TextInputType.emailAddress,
            maxLength: 255,
            ltr: true,
            validator: (v) => v.trim().isEmpty ||
                    RegExp(r"^[A-Za-z0-9._%+'\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)+$")
                        .hasMatch(v.trim())
                ? null
                : l10n.profileInvalidEmail),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            key: ValueKey(_gender),
            initialValue: _gender,
            decoration: _decoration(l10n.profileGender),
            items: [
              const DropdownMenuItem(value: '', child: Text('—')),
              DropdownMenuItem(value: 'MALE', child: Text(l10n.profileMale)),
              DropdownMenuItem(
                  value: 'FEMALE', child: Text(l10n.profileFemale)),
            ],
            onChanged: (v) => _gender = v ?? '',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            onTap: _pickBirthDate,
            child: InputDecorator(
              isEmpty: _birthDate.isEmpty,
              decoration: _decoration(
                l10n.profileBirthDate,
                suffix: _birthDate.isEmpty
                    ? const Icon(Icons.calendar_today_outlined)
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _birthDate = ''),
                      ),
              ),
              child: Text(_birthDate, textDirection: TextDirection.ltr),
            ),
          ),
        ),
        _submit(l10n.addressSave, _saving, _save),
      ]);

  Widget _password(AppLocalizations l10n) =>
      _card(l10n.passwordChangeTitle, _passwordKey, _passwordError, [
        _field(_current, l10n.passwordCurrent,
            secret: true,
            validator: (v) => v.isEmpty ? l10n.addressRequiredField : null),
        // The server trims the new password, so spaces at either end would
        // be silently dropped.
        _field(_next, l10n.passwordNew, secret: true, validator: (v) {
          if (v != v.trim()) return l10n.passwordNoEdgeSpaces;
          return v.length < 8 ? l10n.passwordTooShort : null;
        }),
        _field(_repeat, l10n.passwordRepeat,
            secret: true,
            validator: (v) => v == _next.text ? null : l10n.passwordMismatch),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(l10n.passwordSignsOutOthers,
              style: Theme.of(context).textTheme.bodySmall),
        ),
        _submit(l10n.passwordChangeTitle, _changing, _changePassword),
      ]);
}
