export type AdminSubscriptionNoticeKind = "scheduled_cancel" | "subscription_ended";

type SubscriptionState = {
  cancel_at_period_end?: unknown;
  status?: unknown;
};

/**
 * Only notify on a real transition. Stripe retries are deduped by event id in
 * the table; repeat subscription updates that still carry the cancel flag are
 * not new cancellation requests.
 */
export function subscriptionCancellationNoticeKind(
  eventType: string,
  subscription: SubscriptionState,
  previousAttributes?: Record<string, unknown> | null,
): AdminSubscriptionNoticeKind | null {
  if (
    eventType === "customer.subscription.updated"
    && subscription.cancel_at_period_end === true
    && previousAttributes?.cancel_at_period_end === false
  ) {
    return "scheduled_cancel";
  }

  if (
    eventType === "customer.subscription.updated"
    && subscription.status === "canceled"
    && previousAttributes?.status !== "canceled"
    && previousAttributes?.cancel_at_period_end !== true
  ) {
    return "subscription_ended";
  }

  if (eventType === "customer.subscription.deleted" && subscription.cancel_at_period_end !== true) {
    return "subscription_ended";
  }

  return null;
}
