import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/saved_card.dart';
import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../widgets/page_column.dart';

/// The cards the customer saved while paying. They live with the card
/// provider; here they can only be seen and removed.
class CardsScreen extends StatefulWidget {
  const CardsScreen({super.key});

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  List<SavedCard>? _cards;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = authService.token;
    if (token == null) return;
    try {
      final cards = await context.read<ApiClient>().savedCards(token);
      if (mounted) setState(() => _cards = cards);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _remove(SavedCard card) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l10n.cardsRemoveTitle),
        content: Text(l10n.cardsRemoveBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: Text(l10n.commonCancel)),
          FilledButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: Text(l10n.cardsRemove)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final token = authService.token;
    if (token == null) return;
    final api = context.read<ApiClient>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.deleteSavedCard(token, card.id);
      if (mounted) {
        setState(() => _cards = [
              for (final c in _cards ?? <SavedCard>[])
                if (c.id != card.id) c
            ]);
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cardsFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final cards = _cards;

    Widget body() {
      if (_failed && cards == null) {
        return Center(child: Text(l10n.cardsFailed));
      }
      if (cards == null) {
        return const Center(child: CircularProgressIndicator());
      }
      if (cards.isEmpty) {
        return Center(
            child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l10n.cardsEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.outline))));
      }
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final c = cards[i];
          return Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.credit_card),
              // The digits keep their order in Arabic.
              title: Text('${c.brandName}  \u2066•••• ${c.last4}\u2069'),
              subtitle: c.expiry.isEmpty
                  ? null
                  : Text('${l10n.cardsExpires} \u2066${c.expiry}\u2069'),
              trailing: IconButton(
                tooltip: l10n.cardsRemove,
                icon: Icon(Icons.delete_outline, color: scheme.error),
                onPressed: () => _remove(c),
              ),
            ),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsPaymentMethods)),
      body: PageColumn(child: body()),
    );
  }
}
