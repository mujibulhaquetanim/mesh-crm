require 'rails_helper'

# Facebook ad context (agentic-str spec 2026-11-04 §5.1): Meta's ad `referral`
# reaches the platform API on the customer's message, as
# `content_attributes['referral']` (the key WhatsApp already uses upstream).
#
# Where Meta puts it (developers.facebook.com, read 2026-12-05):
#   first message from an ad   messaging[].message.referral
#   Get Started postback       messaging[].postback.referral
#   re-entry, existing thread  messaging[].referral          (bare event, no text)
# Meta only includes it on a message when the Page subscription has BOTH
# `messages` and `messaging_referrals`.
RSpec.describe Custom::FacebookAdReferral do
  let(:ad_referral) do
    {
      source: 'ADS', type: 'OPEN_THREAD', ad_id: '120000000001',
      ads_context_data: { ad_title: 'Black pant', photo_url: 'https://scontent.xx.fbcdn.net/x.jpg', post_id: '1_2' }
    }
  end

  def payload(messaging)
    { messaging: { sender: { id: '3383290475046708' }, recipient: { id: '117172741761305' } }.merge(messaging) }.to_json
  end

  describe 'parser' do
    it 'reads a referral on the message' do
      json = payload(message: { mid: 'm1', text: 'dam koto', referral: ad_referral })
      expect(Integrations::Facebook::MessageParser.new(json).referral['ad_id']).to eq('120000000001')
    end

    it 'reads a referral on a postback' do
      json = payload(postback: { mid: 'm2', title: 'Get Started', payload: 'GET_STARTED', referral: ad_referral })
      expect(Integrations::Facebook::MessageParser.new(json).referral['ad_id']).to eq('120000000001')
    end

    it 'reads a bare referral event' do
      json = payload(referral: ad_referral)
      expect(Integrations::Facebook::MessageParser.new(json).referral['ad_id']).to eq('120000000001')
    end

    it 'returns nil without a referral' do
      expect(Integrations::Facebook::MessageParser.new(payload(message: { mid: 'm3', text: 'hi' })).referral).to be_nil
    end

    it 'drops a referral that is not a Hash or is over 4 KB as JSON' do
      expect(Integrations::Facebook::MessageParser.new(payload(message: { mid: 'm4', text: 'x', referral: 'ADS' })).referral).to be_nil
      huge = ad_referral.merge(ref: 'x' * 5000)
      expect(Integrations::Facebook::MessageParser.new(payload(message: { mid: 'm5', text: 'x', referral: huge })).referral).to be_nil
    end
  end

  describe 'message builder' do
    # Before the `let!`: creating the channel subscribes the Page to Meta.
    before do
      stub_request(:post, /graph.facebook.com/)
      allow(Koala::Facebook::API).to receive(:new).and_return(fb_object)
      allow(fb_object).to receive(:get_object).and_return({ name: 'Sample Customer' }.with_indifferent_access)
    end

    let!(:facebook_channel) { create(:channel_facebook_page) }
    let(:fb_object) { double }

    def build_message(json, outgoing_echo: false)
      parser = Integrations::Facebook::MessageParser.new(json)
      Messages::Facebook::MessageBuilder.new(parser, facebook_channel.inbox, outgoing_echo: outgoing_echo).perform
      facebook_channel.inbox.messages.order(:id).last
    end

    it 'copies the referral onto an incoming message' do
      message = build_message(payload(message: { mid: 'm6', text: 'দাম কত?', referral: ad_referral }))
      expect(message.content_attributes['referral']['ad_id']).to eq('120000000001')
      expect(message.content_attributes['referral']['ads_context_data']['ad_title']).to eq('Black pant')
    end

    it 'never copies it onto an outgoing echo' do
      json = { messaging: { sender: { id: '117172741761305' }, recipient: { id: '3383290475046708' },
                            message: { mid: 'm7', text: 'reply', is_echo: true, referral: ad_referral } } }.to_json
      message = build_message(json, outgoing_echo: true)
      expect(message.content_attributes).not_to have_key('referral')
    end

    it 'adds nothing to a plain message' do
      message = build_message(payload(message: { mid: 'm8', text: 'hello' }))
      expect(message.content_attributes).not_to have_key('referral')
    end
  end

  describe 'bare referral held for the next message' do
    before do
      stub_request(:post, /graph.facebook.com/)
      allow(Koala::Facebook::API).to receive(:new).and_return(fb_object)
      allow(fb_object).to receive(:get_object).and_return({ name: 'Sample Customer' }.with_indifferent_access)
    end

    let!(:facebook_channel) { create(:channel_facebook_page, page_id: '117172741761305') }
    let(:fb_object) { double }
    let(:hold_key) { "custom:fb_ad_referral:#{facebook_channel.inbox.id}:3383290475046708" }

    after { Redis::Alfred.delete(hold_key) }

    def build_message(json)
      parser = Integrations::Facebook::MessageParser.new(json)
      Messages::Facebook::MessageBuilder.new(parser, facebook_channel.inbox).perform
      facebook_channel.inbox.messages.order(:id).last
    end

    it 'holds a bare referral for 24 hours and attaches it to the next incoming message only once' do
      Custom::FacebookReferralHoldJob.perform_now(payload(referral: ad_referral))
      expect(Redis::Alfred.ttl(hold_key)).to be_between(1, 86_400)

      first = build_message(payload(message: { mid: 'h1', text: 'price?' }))
      expect(first.content_attributes['referral']['ad_id']).to eq('120000000001')

      second = build_message(payload(message: { mid: 'h2', text: 'and black?' }))
      expect(second.content_attributes).not_to have_key('referral')
    end

    it 'lets a referral on the message itself win, and consumes the held one' do
      Custom::FacebookReferralHoldJob.perform_now(payload(referral: ad_referral.merge(ad_id: '999')))
      message = build_message(payload(message: { mid: 'h3', text: 'price?', referral: ad_referral }))
      expect(message.content_attributes['referral']['ad_id']).to eq('120000000001')
      expect(Redis::Alfred.get(hold_key)).to be_nil
    end

    it 'ignores a bare referral for a page no inbox has' do
      json = { messaging: { sender: { id: '3383290475046708' }, recipient: { id: '000' }, referral: ad_referral } }.to_json
      expect { Custom::FacebookReferralHoldJob.perform_now(json) }.not_to raise_error
      expect(Redis::Alfred.get(hold_key)).to be_nil
    end

    it 'registers a :referral hook with the Messenger bot' do
      expect(Facebook::Messenger::Bot.hooks).to have_key(:referral)
    end
  end

  describe 'page subscription' do
    let(:channel) do
      allow(Facebook::Messenger::Subscriptions).to receive(:subscribe).and_return(true)
      create(:channel_facebook_page)
    end

    it 'adds messaging_referrals and keeps every upstream field' do
      channel
      expect(Facebook::Messenger::Subscriptions).to receive(:subscribe).with(
        hash_including(subscribed_fields: match_array(%w[messages message_deliveries message_echoes message_reads standby
                                                         messaging_handovers messaging_postbacks messaging_referrals]))
      )
      channel.subscribe
    end

    it 'resubscribes every Facebook Page channel once' do
      allow(Facebook::Messenger::Subscriptions).to receive(:subscribe).and_return(true)
      create_list(:channel_facebook_page, 2)
      expect(Facebook::Messenger::Subscriptions).to receive(:subscribe).twice
      expect(described_class.resubscribe_all).to eq(2)
    end
  end
end
