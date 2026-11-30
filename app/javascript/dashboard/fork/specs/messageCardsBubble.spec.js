import { computed } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { describe, expect, it, vi } from 'vitest';
import Message from 'dashboard/components-next/message/Message.vue';
import CardsBubble from '../CardsBubble.vue';
import TextBubble from 'dashboard/components-next/message/bubbles/Text/Index.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({ useRoute: () => ({ params: {}, query: {} }) }));
vi.mock('dashboard/composables', () => ({ useTrack: vi.fn() }));
vi.mock('dashboard/composables/useTranslations', () => ({
  useTranslations: () => ({
    hasTranslations: computed(() => false),
    translationContent: computed(() => ''),
  }),
}));
vi.mock('shared/composables/useBranding', () => ({
  useBranding: () => ({ replaceInstallationName: text => text }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: name =>
    computed(() => {
      if (name === 'getMessageTranslationState') return () => ({});
      if (name === 'inboxes/getInbox') return () => ({});
      if (name === 'getAutoTranslate') return {};
      return undefined;
    }),
}));

const bag = {
  title: 'Red bag',
  actions: [{ type: 'link', text: 'View', uri: 'https://shop.example.com/r' }],
};

const mountMessage = props =>
  shallowMount(Message, {
    props: {
      id: 1,
      messageType: 1,
      status: 'sent',
      conversationId: 1,
      createdAt: 1,
      currentUserId: 1,
      content: 'Here are our bags',
      ...props,
    },
  });

describe('Message picks the cards bubble', () => {
  it('draws a cards message with the cards bubble', () => {
    const wrapper = mountMessage({
      contentType: 'cards',
      contentAttributes: { items: [bag] },
    });
    expect(wrapper.findComponent(CardsBubble).exists()).toBe(true);
    expect(wrapper.findComponent(TextBubble).exists()).toBe(false);
  });

  it('keeps the text bubble for plain text and deleted cards', () => {
    expect(
      mountMessage({ contentType: 'text' }).findComponent(TextBubble).exists()
    ).toBe(true);
    const deleted = mountMessage({
      contentType: 'cards',
      contentAttributes: { items: [bag], deleted: true },
    });
    expect(deleted.findComponent(CardsBubble).exists()).toBe(false);
    expect(deleted.findComponent(TextBubble).exists()).toBe(true);
  });
});
