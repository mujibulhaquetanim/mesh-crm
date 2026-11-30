// Product cards in the conversation view.
//
// A message sent with `content_type: 'cards'` carries its cards in
// `content_attributes.items` ({ title, description, media_url, actions }).
// Upstream's dashboard has no bubble for that content type, so the message
// falls through to the text bubble and the agent sees only the intro text.
// These helpers decide when the cards bubble draws a message and turn the
// stored items into what it shows.
//
// Items arrive camelCased (MessageList converts keys deeply), and any API
// client can post them, so every field is checked: a card needs a title,
// photos and buttons are kept only for http(s) addresses.

const MAX_TEXT = 500;

const text = value =>
  typeof value === 'string' ? value.trim().slice(0, MAX_TEXT) : '';

export const safeWebUrl = value => {
  if (typeof value !== 'string' || !value.trim()) return null;
  try {
    const url = new URL(value.trim());
    return ['http:', 'https:'].includes(url.protocol) ? url.href : null;
  } catch {
    return null;
  }
};

const linkOf = action => {
  if (!action || typeof action !== 'object') return null;
  if (action.type && action.type !== 'link') return null;
  const uri = safeWebUrl(action.uri);
  if (!uri) return null;
  return { text: text(action.text) || uri, uri };
};

const cardOf = item => {
  if (!item || typeof item !== 'object') return null;
  const title = text(item.title);
  if (!title) return null;
  const actions = Array.isArray(item.actions) ? item.actions : [];
  return {
    title,
    description: text(item.description),
    mediaUrl: safeWebUrl(item.mediaUrl ?? item.media_url),
    links: actions.map(linkOf).filter(Boolean),
  };
};

export const productCardsOf = contentAttributes => {
  const items = contentAttributes?.items;
  if (!Array.isArray(items)) return [];
  return items.map(cardOf).filter(Boolean);
};

export const rendersAsProductCards = (contentType, contentAttributes) =>
  contentType === 'cards' &&
  !contentAttributes?.deleted &&
  productCardsOf(contentAttributes).length > 0;
