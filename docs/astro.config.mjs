// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

// A Ajuda é servida pelo Rails como arquivo estático em /help (public/help na imagem de produção).
export default defineConfig({
  base: '/help',
  integrations: [
    starlight({
      title: 'Ajuda do Prompto',
      // Idioma único na raiz: sem prefixo na URL e sem seletor de idioma.
      locales: {
        root: { label: 'Português do Brasil', lang: 'pt-BR' },
      },
      // Cada pasta de src/content/docs/ é uma seção do menu lateral; a ordem das páginas vem do
      // `sidebar.order` de cada uma.
      sidebar: [
        { label: 'Visão geral', link: '/' },
        { label: 'Começando', items: [{ autogenerate: { directory: 'comecar' } }] },
        { label: 'Prompts', items: [{ autogenerate: { directory: 'prompts' } }] },
        { label: 'Equipes e perfil', items: [{ autogenerate: { directory: 'conta' } }] },
      ],
      // A mesma fonte do app (Inter, do Google Fonts, como em shared/_typography_assets).
      head: [
        { tag: 'link', attrs: { rel: 'preconnect', href: 'https://fonts.googleapis.com' } },
        { tag: 'link', attrs: { rel: 'preconnect', href: 'https://fonts.gstatic.com', crossorigin: true } },
        {
          tag: 'link',
          attrs: {
            rel: 'stylesheet',
            href: 'https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap',
          },
        },
      ],
      customCss: ['./src/styles/prompto.css'],
      // Um endereço inexistente em /help/ cai no 404 do Rails (public/404.html), não no do Starlight.
      disable404Route: true,
      // O lugar dos ícones sociais no cabeçalho recebe o link "Voltar para o Prompto".
      components: {
        SocialIcons: './src/components/VoltarParaOPrompto.astro',
      },
    }),
  ],
});
