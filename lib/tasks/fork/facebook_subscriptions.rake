# Fork task (net-new file — no upstream overlap, so upstream merges never conflict).
# Thin shim over Custom::FacebookAdReferral.resubscribe_all; logic and tests
# live in custom/ and spec/custom/.
#
#   bundle exec rails fork:facebook:resubscribe
#
# Run ONCE after the release that adds `messaging_referrals` to the Page
# subscription (Facebook ad context), so Pages connected before it get the field.
# New and re-authorised Pages get it from Custom::Channel::FacebookPage#subscribe.
# Idempotent: subscribing again with the same fields is harmless.
namespace :fork do
  namespace :facebook do
    desc 'Re-subscribe every Facebook Page channel (adds messaging_referrals)'
    task resubscribe: :environment do
      puts "Re-subscribed #{Custom::FacebookAdReferral.resubscribe_all} Facebook Page channel(s)."
    end
  end
end
