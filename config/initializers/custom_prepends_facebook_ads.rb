# Fork: Facebook ad context (agentic-str spec 2026-11-04). The ad a Messenger
# customer came from is copied onto their incoming message as
# content_attributes['referral']. Neither target ships a `prepend_mod_with`
# hook, so the overlay is prepended here — same mechanism and reasoning as
# config/initializers/custom_prepends.rb. See
# custom/app/services/custom/facebook_ad_referral.rb.
Rails.application.config.to_prepare do
  Custom::PrependOnce.call(Integrations::Facebook::MessageParser, Custom::FacebookAdReferral::ParserReferral)
  Custom::PrependOnce.call(Messages::Facebook::MessageBuilder, Custom::FacebookAdReferral::BuilderReferral)
end
