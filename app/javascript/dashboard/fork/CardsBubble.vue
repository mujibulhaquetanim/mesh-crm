<script setup>
// Draws a `cards` message: the intro text, then one tile per product card
// (photo, title, description, link buttons), the way the customer got it.
import { computed, reactive } from 'vue';
import BaseBubble from 'next/message/bubbles/Base.vue';
import FormattedContent from 'next/message/bubbles/Text/FormattedContent.vue';
import { useMessageContext } from 'next/message/provider.js';
import { productCardsOf } from './productCards';

const { content, contentAttributes } = useMessageContext();

const cards = computed(() => productCardsOf(contentAttributes.value));
const brokenPhotos = reactive(new Set());
</script>

<template>
  <BaseBubble class="px-4 py-3" data-bubble-name="cards">
    <div class="flex flex-col gap-3 min-w-0">
      <FormattedContent v-if="content" :content="content" />
      <ul class="flex gap-2 overflow-x-auto pb-1 m-0 p-0 list-none">
        <li
          v-for="(card, index) in cards"
          :key="index"
          class="flex flex-col shrink-0 w-48 rounded-lg overflow-hidden bg-n-alpha-3 text-n-slate-12"
          data-card
        >
          <img
            v-if="card.mediaUrl && !brokenPhotos.has(index)"
            :src="card.mediaUrl"
            :alt="card.title"
            loading="lazy"
            referrerpolicy="no-referrer"
            class="skip-context-menu w-full h-32 object-cover bg-n-alpha-2"
            @error="brokenPhotos.add(index)"
          />
          <div class="flex flex-col gap-1 p-2 min-w-0">
            <p class="m-0 text-sm font-medium break-words">{{ card.title }}</p>
            <p
              v-if="card.description"
              class="m-0 text-xs text-n-slate-11 break-words line-clamp-3"
            >
              {{ card.description }}
            </p>
            <a
              v-for="link in card.links"
              :key="link.uri"
              :href="link.uri"
              target="_blank"
              rel="noopener noreferrer nofollow"
              class="mt-1 block text-center text-xs font-medium rounded-md px-2 py-1 bg-n-alpha-2 text-n-blue-11 hover:underline truncate"
            >
              {{ link.text }}
            </a>
          </div>
        </li>
      </ul>
    </div>
  </BaseBubble>
</template>
