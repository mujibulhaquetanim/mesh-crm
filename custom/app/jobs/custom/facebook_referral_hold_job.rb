# Holds a bare Messenger ad referral (the customer re-entered an existing
# thread from a click-to-Messenger ad, so no message carries it) for that
# customer's next incoming message. See Custom::FacebookAdReferral::Hold.
class Custom::FacebookReferralHoldJob < ApplicationJob
  queue_as :default

  def perform(referral_json)
    parser = ::Integrations::Facebook::MessageParser.new(referral_json)
    # On an incoming event the Page is the recipient and the customer the sender.
    Custom::FacebookAdReferral::Hold.store(page_id: parser.recipient_id, psid: parser.sender_id, referral: parser.referral)
  end
end
