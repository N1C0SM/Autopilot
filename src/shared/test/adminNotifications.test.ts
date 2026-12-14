import { describe, expect, it } from "vitest";
import { subscriptionCancellationNoticeKind } from "../../../supabase/functions/_shared/adminNotifications";

describe("admin subscription notifications", () => {
  it("announces only the transition to a scheduled cancellation", () => {
    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.updated",
      { cancel_at_period_end: true, status: "active" },
      { cancel_at_period_end: false },
    )).toBe("scheduled_cancel");

    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.updated",
      { cancel_at_period_end: true, status: "active" },
      { cancel_at_period_end: true },
    )).toBeNull();
    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.updated",
      { cancel_at_period_end: true, status: "active" },
    )).toBeNull();
  });

  it("announces immediate termination but not the scheduled end-of-period event again", () => {
    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.deleted",
      { cancel_at_period_end: false, status: "canceled" },
    )).toBe("subscription_ended");
    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.deleted",
      { cancel_at_period_end: true, status: "canceled" },
    )).toBeNull();
  });

  it("announces a cancellation reflected as a status transition", () => {
    expect(subscriptionCancellationNoticeKind(
      "customer.subscription.updated",
      { cancel_at_period_end: false, status: "canceled" },
      { status: "active" },
    )).toBe("subscription_ended");
  });
});
