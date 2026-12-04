abstract final class AssistantRoutes {
  static const chat = '/assistant';
  static const settings = '/settings/ai';
  static String cancel(String subscriptionId) =>
      '/subscriptions/$subscriptionId/cancel';
}
