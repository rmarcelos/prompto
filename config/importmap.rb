pin "application"
pin "dompurify" # @3.5.1
pin "help_grid_editor"
# O lib/index.js publicado só reexporta dezenas de arquivos relativos e não funciona baixado sozinho;
# este é um build em arquivo único (a origem está na 1ª linha do arquivo). Um `importmap pristine`
# ou `update` traria o índice de volta e quebraria os dropdowns do Bootstrap.
pin "@popperjs/core", to: "@popperjs--core.js" # @2.11.8
pin "bootstrap" # @5.3.8
pin "@hotwired/turbo-rails", to: "turbo.min.js", preload: true
# Build esm-browser.prod: inclui o compilador de templates que o editor de prompts usa.
pin "vue" # @3.5.47
pin "vue_global"
