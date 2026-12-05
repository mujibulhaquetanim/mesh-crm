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

  # Prepended onto Messages::Facebook::MessageBuilder.
  module BuilderReferral
    private

    def message_params
      params = super
      return params if @outgoing_echo

      referral = response.referral
      return params if referral.blank?

      params.merge(content_attributes: params[:content_attributes].merge(referral: referral))
    end
  end
end
