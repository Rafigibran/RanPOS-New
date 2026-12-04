// Offline sync queue: pure logic only, no Supabase dependency, so
// it can be unit tested. Every queued record carries an idempotency
// key (the sale UUID). Re-enqueueing the same key never creates a
// second entry, which prevents duplicate sales when a retry happens
// after a partially completed upload.
class SyncItem {
  final String idempotencyKey;
  final String entity;
  final String entityId;
  final String payloadJson;
  final int attempts;
  final String status;
  const SyncItem({
    required this.idempotencyKey,
    required this.entity,
    required this.entityId,
    required this.payloadJson,
    this.attempts = 0,
    this.status = 'pending',
  });
  SyncItem copyWith({int? attempts, String? status}) => SyncItem(
    idempotencyKey: idempotencyKey,
    entity: entity,
    entityId: entityId,
    payloadJson: payloadJson,
    attempts: attempts ?? this.attempts,
    status: status ?? this.status,
  );
}

List<SyncItem> enqueueUnique(List<SyncItem> queue, SyncItem item) {
  if (queue.any((q) => q.idempotencyKey == item.idempotencyKey)) {
    return queue;
  }
  return [...queue, item];
}

List<SyncItem> markSynced(List<SyncItem> queue, String key) =>
    queue.where((q) => q.idempotencyKey != key).toList();

List<SyncItem> markFailed(List<SyncItem> queue, String key) => queue
    .map(
      (q) => q.idempotencyKey == key
          ? q.copyWith(attempts: q.attempts + 1, status: 'failed')
          : q,
    )
    .toList();

int pendingCount(List<SyncItem> queue) =>
    queue.where((q) => q.status == 'pending').length;
