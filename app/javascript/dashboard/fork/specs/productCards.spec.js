import { computed } from 'vue';
import { mount } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import {
  productCardsOf,
  rendersAsProductCards,
  safeWebUrl,
} from '../productCards';
import CardsBubble from '../CardsBubble.vue';

const mocks = vi.hoisted(() => ({ content: '', contentAttributes: {} }));

vi.mock('next/message/provider.js', () => ({
  useMessageContext: () => ({
    content: computed(() => mocks.content),
    contentAttributes: computed(() => mocks.contentAttributes),
  }),
}));
vi.mock('next/message/bubbles/Base.vue', () => ({
  default: { template: '<div class="base"><slot /></div>' },
}));
vi.mock('next/message/bubbles/Text/FormattedContent.vue', () => ({
  default: {
    props: ['content'],
    template: '<p class="intro">{{ content }}</p>',
  },
}));

// Built from parts: a literal script URL trips eslint's no-script-url.
const SCRIPT_URL = ['javascript', 'alert(1)'].join(':');

const bag = {
  title: 'Red bag',
  description: '৳1,200',
  mediaUrl: 'https://cdn.example.com/red.jpg',
  actions: [{ type: 'link', text: 'View', uri: 'https://shop.example.com/r' }],
};

describe('safeWebUrl', () => {
  it('keeps http and https addresses', () => {
    expect(safeWebUrl('https://a.example/x')).toBe('https://a.example/x');
    expect(safeWebUrl('http://a.example/')).toBe('http://a.example/');
  });

  it.each([SCRIPT_URL, 'data:text/html,<b>x</b>', 'not a url', '', null, 42])(
    'drops %s',
    value => {
      expect(safeWebUrl(value)).toBeNull();
    }
  );
});

describe('productCardsOf', () => {
  it('reads camelCased items', () => {
    expect(productCardsOf({ items: [bag] })).toEqual([
      {
        title: 'Red bag',
        description: '৳1,200',
        mediaUrl: 'https://cdn.example.com/red.jpg',
        links: [{ text: 'View', uri: 'https://shop.example.com/r' }],
      },
    ]);
  });

  it('also reads a snake_case media_url', () => {
    const [card] = productCardsOf({
      items: [{ title: 'Bag', media_url: 'https://cdn.example.com/b.jpg' }],
    });
    expect(card.mediaUrl).toBe('https://cdn.example.com/b.jpg');
  });

  it('drops cards without a title and unsafe photos and buttons', () => {
    const cards = productCardsOf({
      items: [
        { title: '  ', mediaUrl: 'https://cdn.example.com/x.jpg' },
        null,
        'text',
        {
          title: 'Wallet',
          mediaUrl: SCRIPT_URL,
          actions: [
            { type: 'link', text: 'Bad', uri: SCRIPT_URL },
            { type: 'postback', text: 'Buy', payload: 'BUY' },
            { type: 'link', uri: 'https://shop.example.com/w' },
          ],
        },
      ],
    });
    expect(cards).toEqual([
      {
        title: 'Wallet',
        description: '',
        mediaUrl: null,
        links: [
          {
            text: 'https://shop.example.com/w',
            uri: 'https://shop.example.com/w',
          },
        ],
      },
    ]);
  });

  it('returns nothing when items is missing or not a list', () => {
    expect(productCardsOf(undefined)).toEqual([]);
    expect(productCardsOf({})).toEqual([]);
    expect(productCardsOf({ items: 'x' })).toEqual([]);
  });
});

describe('rendersAsProductCards', () => {
  it('is true for a cards message with a usable card', () => {
    expect(rendersAsProductCards('cards', { items: [bag] })).toBe(true);
  });

  it('is false for other content types', () => {
    expect(rendersAsProductCards('text', { items: [bag] })).toBe(false);
  });

  it('is false for a deleted cards message, so the text bubble says so', () => {
    expect(
      rendersAsProductCards('cards', { items: [bag], deleted: true })
    ).toBe(false);
  });

  it('is false when no card survives, so the intro text still shows', () => {
    expect(rendersAsProductCards('cards', { items: [{ title: '' }] })).toBe(
      false
    );
  });
});

describe('CardsBubble', () => {
  beforeEach(() => {
    mocks.content = 'Here are our red bags';
    mocks.contentAttributes = {
      items: [bag, { title: 'Blue bag', actions: [] }],
    };
  });

  it('shows the intro text and one tile per card', () => {
    const wrapper = mount(CardsBubble);
    expect(wrapper.find('.intro').text()).toBe('Here are our red bags');
    const tiles = wrapper.findAll('[data-card]');
    expect(tiles).toHaveLength(2);
    expect(tiles[0].text()).toContain('Red bag');
    expect(tiles[0].text()).toContain('৳1,200');
    expect(tiles[1].text()).toContain('Blue bag');
  });

  it('draws the photo and a link that opens in a new tab', () => {
    const wrapper = mount(CardsBubble);
    const tile = wrapper.findAll('[data-card]')[0];
    expect(tile.find('img').attributes('src')).toBe(
      'https://cdn.example.com/red.jpg'
    );
    const link = tile.find('a');
    expect(link.attributes('href')).toBe('https://shop.example.com/r');
    expect(link.attributes('target')).toBe('_blank');
    expect(link.attributes('rel')).toContain('noopener');
    expect(wrapper.findAll('[data-card]')[1].find('img').exists()).toBe(false);
  });

  it('hides a photo that fails to load', async () => {
    const wrapper = mount(CardsBubble);
    await wrapper.find('img').trigger('error');
    expect(wrapper.findAll('[data-card]')[0].find('img').exists()).toBe(false);
  });

  it('has no intro paragraph when the message has no text', () => {
    mocks.content = '';
    const wrapper = mount(CardsBubble);
    expect(wrapper.find('.intro').exists()).toBe(false);
  });
});
