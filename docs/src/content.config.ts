import { defineCollection } from 'astro:content';
import { docsLoader, i18nLoader } from '@astrojs/starlight/loaders';
import { docsSchema, i18nSchema } from '@astrojs/starlight/schema';

export const collections = {
  docs: defineCollection({ loader: docsLoader(), schema: docsSchema() }),
  // Traduções da interface do Starlight que faltam no pt embutido (src/content/i18n/pt-BR.json).
  i18n: defineCollection({ loader: i18nLoader(), schema: i18nSchema() }),
};
