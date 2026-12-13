---
title: Categorias e etiquetas
description: Como categorias e tags organizam os prompts e ajudam a encontrá-los.
sidebar:
  order: 2
---

Categorias e etiquetas (as **tags**) organizam os prompts e ajudam a encontrá-los.

## Categoria

Todo prompt tem uma categoria, e só uma. No editor, digite no campo **Buscar categoria...** e escolha na lista com um clique ou pelo teclado: **Enter** escolhe a primeira opção, e **Tab** passa pelas opções (Enter escolhe a que estiver marcada). A busca não diferencia maiúsculas, minúsculas nem acentos: "marketing" e "márketing" acham **Marketing**. **Esc** fecha a lista. Se você sair do campo sem escolher, ele volta a mostrar a categoria já escolhida. Para trocar, clique no **×** ao lado da categoria escolhida e escolha outra.

Se a categoria que você procura não existe, a última opção da lista é **Criar categoria “…”**, com o texto que você digitou. Ela cria a categoria e já a escolhe para o prompt. O nome tem até 50 caracteres. Não dá para criar uma categoria com o nome de outra que já existe, mesmo com outras maiúsculas e minúsculas: nesse caso, a lista já mostra a que existe.

Na página de um prompt, o nome da categoria leva à lista dos prompts dessa categoria.

## Tags

Um prompt pode ter até 3 tags. No editor, clique em **Adicionar tags**: a janela **Selecionar tags** abre com o cursor no campo **Buscar tag...**. Digite para filtrar a lista. A busca não diferencia maiúsculas, minúsculas nem acentos: "acao" acha **ação**. Marque as tags com um clique ou pelo teclado: **Enter** no campo marca a primeira tag da lista e limpa o campo para a próxima busca, e **Tab** passa pelas tags, onde **Espaço** ou **Enter** marcam e desmarcam. O contador mostra quantas estão marcadas ("2 de 3"). Com 3 marcadas, as outras ficam desabilitadas até você desmarcar uma. **Limpar seleção** desmarca todas. **Concluir**, o **×** ou **Esc** fecham a janela, e as tags marcadas são gravadas quando você salva o prompt.

Se a tag que você procura não existe, a última opção da lista é **Criar etiqueta “…”**, com o texto que você digitou. Ela cria a tag e já a marca. Com 3 tags marcadas, essa opção fica desabilitada. Se ela for a única opção da lista, **Enter** no campo também cria. As tags são gravadas em minúsculas e têm até 30 caracteres. Não dá para criar uma tag com o nome de outra que já existe, mesmo com outras maiúsculas e minúsculas: nesse caso, a lista já mostra a que existe.

## Encontrar por categoria ou por tag

- Em **Prompts** e no perfil, **Filtrar categoria:** mostra só os prompts de uma categoria.
- Na busca, a opção **Apenas nas tags** procura só nas tags dos prompts.

## De onde vêm as categorias e as tags

A lista de categorias é a mesma para todas as pessoas. Qualquer pessoa com login cria uma categoria pelo editor, como explicado acima, e ela passa a aparecer para todos. Só administradores e moderadores renomeiam e excluem categorias, como explicado abaixo.

A lista de tags também é a mesma para todas as pessoas. Qualquer pessoa com login cria uma tag pelo editor, como explicado acima, e ela passa a aparecer para todos, mesmo que o prompt não seja salvo. Só administradores e moderadores renomeiam e excluem tags, como explicado abaixo.

## Renomear, juntar e excluir

Administradores e moderadores cuidam das categorias e das tags na página **Categorias e etiquetas**, no menu da conta (o botão com o ícone de pessoa, no topo). Quem não é administrador nem moderador não vê esse item, e a página não abre para essa pessoa.

A página tem duas abas, **Categorias** e **Etiquetas** (as tags). Cada linha mostra o nome e em quantos prompts ele está, contando todos os prompts, inclusive os privados. No topo de cada aba, **Nova categoria** e **Nova etiqueta** criam, com as mesmas regras do editor.

- **Renomear** abre o campo **Novo nome** na própria linha. O nome novo segue as regras de quando ele é criado e não pode ser o de outra categoria ou tag que já existe, mesmo com outras maiúsculas e minúsculas. Nesse caso, a página mostra o erro, e o caminho é juntar as duas, como explicado abaixo. Os prompts continuam com a categoria ou a tag renomeada.
- **Excluir** abre, na própria linha, o que vai acontecer com os prompts, e só exclui depois de mais um clique:
  - uma categoria sem prompts sai em **Excluir categoria**;
  - uma categoria com prompts só sai com uma **Categoria de destino**, escolhida da lista de nomes. Em **Mover os prompts e excluir**, os prompts dela passam para a de destino, e ela é excluída. Assim, nenhum prompt fica sem categoria;
  - uma tag sai, em **Excluir etiqueta**, dos prompts em que está, e eles ficam com as outras tags que já tinham. Se você escolher uma **Etiqueta de destino**, ela fica no lugar da excluída nesses prompts. Um prompt que já tinha as duas fica só com a de destino, e nenhum prompt passa de 3 tags.

Para juntar duas categorias ou duas tags parecidas, exclua a que vai sair e escolha a outra como destino. Isso vale, por exemplo, para "Educacao" e "Educação": o Prompto não deixa criar um nome repetido com outras maiúsculas e minúsculas, mas aceita um nome que só difere nos acentos.

A troca é feita de uma vez só: se algo der errado no meio, nenhum prompt muda e nada é excluído.
