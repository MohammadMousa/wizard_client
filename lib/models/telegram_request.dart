/// A started phone sign-in. [requestId] stays on this device. When the server
/// could already send the code, [codeSent] is true; otherwise [botLink] opens
/// the shop's bot, where the customer shares the number once.
class TelegramRequest {
  final String requestId;
  final String? botLink;
  final bool codeSent;
  const TelegramRequest(this.requestId, this.botLink, {this.codeSent = false});
}
