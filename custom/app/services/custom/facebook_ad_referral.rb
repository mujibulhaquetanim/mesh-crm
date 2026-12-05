# Facebook ad context (agentic-str spec 2026-11-04 §5.1).
#
# A customer who taps "Send message" on a click-to-Messenger ad arrives with
# Meta's ad `referral` (ad id, ad title, image, post id). Upstream drops it, so
# the platform's AI cannot tell which product "দাম কত?" is about. This overlay
# copies the referral, as Meta sent it, onto the customer's incoming message as
# `content_attributes['referral']` — the same key upstream WhatsApp uses
# (Whatsapp::IncomingMessageBaseService) — so the platform reads it from the
# ordinary `message_created` webhook.
#
# Meta sends it in three places (developers.facebook.com, read 2026-12-05):
#   first message from an ad   messaging[].message.referral
#   Get Started postback       messaging[].postback.referral
#   re-entry, existing thread  messaging[].referral (a bare event; see Hold)
#
# Pages subscribe to `messaging_referrals` through the Custom::Channel::
# FacebookPage overlay; pages connected earlier are re-subscribed once with
# `bundle exec rails fork:facebook:resubscribe`.
#
# The referral is customer-event data: it is stored, never acted on here. The
# platform validates it before use. Capped at 4 KB so a malformed event cannot
# bloat the message row.
module Custom::FacebookAdReferral
  MAX_BYTES = 4096

  def self.usable(referral)
    return unless referral.is_a?(Hash)
    return if referral.to_json.bytesize > MAX_BYTES

    referral
  end

  # Prepended onto Integrations::Facebook::MessageParser.
  module ParserReferral
    def referral
      Custom::FacebookAdReferral.usable(
        @messaging['referral'] || @messaging.dig('message', 'referral') || @messaging.dig('postback', 'referral')
      )
    end
  end

  # Every Facebook Page channel subscribed again, so pages connected before this
  # overlay also receive `messaging_referrals` (rake fork:facebook:resubscribe).
  # Returns how many were asked.
  def self.resubscribe_all
    count = 0
    Channel::FacebookPage.find_each do |channel|
      channel.subscribe
      count += 1
    end
    count
  end

  # A bare referral (the customer re-entered an existing thread from an ad) has
  # no message to ride on. It is held for that customer's next incoming message
  # in this inbox, for 24 hours, and read once.
  module Hold
    TTL = 1.day

    def self.key(inbox_id, psid)
      "custom:fb_ad_referral:#{inbox_id}:#{psid}"
    end

    def self.store(page_id:, psid:, referral:)
      referral = Custom::FacebookAdReferral.usable(referral)
      return false if referral.nil? || psid.blank? || page_id.blank?

      inbox = Channel::FacebookPage.find_by(page_id: page_id.to_s)&.inbox
      return false if inbox.nil?

      Redis::Alfred.setex(key(inbox.id, psid), referral.to_json, TTL)
      true
    end

    def self.take(inbox_id:, psid:)
      return if psid.blank?

      # GET + DEL in one MULTI, not GETDEL: Redis::Namespace (what $alfred
      # wraps) does not prefix GETDEL, so it would read the bare key and miss.
      k = key(inbox_id, psid)
      raw, = Redis::Alfred.with do |conn|
        conn.multi do |tx|
          tx.get(k)
          tx.del(k)
        end
      end
      raw.present? ? Custom::FacebookAdReferral.usable(JSON.parse(raw)) : nil
    rescue JSON::ParserError
      nil
    end
  end

  # Prepended onto Messages::Facebook::MessageBuilder.
  module BuilderReferral
    private

    def message_params
      params = super
      return params if @outgoing_echo

      # Always consume a held referral: the message's own one wins, and a stale
      # held one must not ride on a later message.
      held = Custom::FacebookAdReferral::Hold.take(inbox_id: @inbox.id, psid: @sender_id)
      referral = response.referral || held
      return params if referral.blank?

      params.merge(content_attributes: params[:content_attributes].merge(referral: referral))
    end
  end
end
