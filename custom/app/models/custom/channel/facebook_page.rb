# Fork overlay for Channel::FacebookPage — a Facebook Page belongs to exactly
# ONE account, platform-wide.
#
# ## Why
#
# Upstream validates `page_id` uniqueness `scoped_to: :account_id`, and the
# table's unique index matched it: `(page_id, account_id)`. So two accounts
# could each hold a row for the same Page — and inbound is resolved by Page
# across every account:
#
#     # lib/integrations/facebook/message_creator.rb:32, :39
#     Channel::FacebookPage.where(page_id: response.sender_id).each do |page|
#
# `.each`, so one customer's Messenger message is delivered into every account
# holding that Page. On a multi-tenant installation that is a cross-tenant
# message leak. Two further sites take an arbitrary single match instead —
# `lib/integrations/facebook/delivery_status.rb:35` and
# `app/controllers/webhooks/instagram_controller.rb:62`, both `find_by` — so
# delivery receipts and IG events route non-deterministically rather than
# duplicating.
#
# A Page's Messenger webhook is registered against the Meta APP, not against an
# account, so there is no coherent way to route it to two owners. The sibling
# channels already hold the stronger invariant:
#
#     channel_instagram       UNIQUE (instagram_id)
#     channel_whatsapp        UNIQUE (phone_number)
#     channel_facebook_pages  UNIQUE (page_id, account_id)   <- the outlier
#
# which reads as an upstream inconsistency rather than a design decision.
#
# ## What this does
#
# The database is the real control — migration `20260830120000` replaces the
# composite index with `UNIQUE (page_id)`. This overlay adds the matching model
# validation so the failure surfaces as a clean 422 instead of a raw
# `PG::UniqueViolation` escaping as a 500.
#
# ⚠ Upstream's `scoped_to: :account_id` validation still runs — a prepended
# module ADDS a validator, it cannot remove one. That is harmless: global
# uniqueness implies per-account uniqueness, so the stronger rule decides. The
# only visible effect is that a same-account duplicate collects the "has already
# been taken" message twice. Deleting upstream's validator instead would be a
# core-flow edit, which this fork does not make.
module Custom::Channel::FacebookPage
  # Upstream's `subscribe` field list, copied: upstream builds it inline, so
  # the overlay must restate it to add one field. ⚠ On every upstream sync,
  # compare this with app/models/channel/facebook_page.rb#subscribe.
  UPSTREAM_SUBSCRIBED_FIELDS = %w[
    messages message_deliveries message_echoes message_reads standby messaging_handovers messaging_postbacks
  ].freeze

  def self.prepended(base)
    base.validates :page_id, uniqueness: true
  end

  # Facebook ad context (agentic-str spec 2026-11-04 §5.1): Meta includes a
  # click-to-Messenger ad's `referral` on the customer's first message only
  # when the Page subscription has BOTH `messages` and `messaging_referrals`,
  # and sends a re-entry from an ad only as a `messaging_referrals` event.
  # See custom/app/services/custom/facebook_ad_referral.rb.
  def subscribe
    # ref https://developers.facebook.com/docs/messenger-platform/reference/webhook-events
    Facebook::Messenger::Subscriptions.subscribe(
      access_token: page_access_token,
      subscribed_fields: UPSTREAM_SUBSCRIBED_FIELDS + %w[messaging_referrals]
    )
  rescue StandardError => e
    Rails.logger.debug { "Rescued: #{e.inspect}" }
    true
  end
end
