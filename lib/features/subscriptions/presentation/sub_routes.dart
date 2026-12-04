/// Paths for the subscription ledger screens.
abstract final class SubRoutes {
  static const list = '/subscriptions';
  static const create = '/subscriptions/new';
  static String detail(String id) => '/subscriptions/$id';
  static String edit(String id) => '/subscriptions/$id/edit';
  static const archived = '/settings/archived';
  static const categories = '/settings/categories';
  static const notifications = '/settings/notifications';
}
