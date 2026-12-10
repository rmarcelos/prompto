require "test_helper"

# T23 (B6): prompt_plain_text é o texto que o usuário copia (card e editor) e o resumo do card.
# A mesma regra está em htmlToPlainText (app/views/prompts/_vue_app.html.erb), que copia o texto
# do editor do autor. A prova de que os dois lados dão o mesmo texto está no relatório da T23.
class PromptsHelperTest < ActionView::TestCase
  # O editor grava assim uma linha digitada sem Enter: texto solto, sem tag, com entidades.
  EDITOR_SINGLE_LINE = "Tom &amp; Jerry &lt;b&gt;&nbsp; x".freeze

  test "B6: cada parágrafo vira uma linha, com apóstrofo, aspas e &amp; sem barras invertidas" do
    html = %(<p>Linha 1: it's "aspas" &amp; mais</p><p>Linha 2</p>)

    assert_equal %(Linha 1: it's "aspas" & mais\nLinha 2), prompt_plain_text(html)
  end

  test "B6: lista sem ordem vira linhas com - e lista ordenada com 1. e 2." do
    html = "<p>Passos:</p><ul><li>item A</li><li>item B</li></ul><ol><li>primeiro</li><li>segundo</li></ol>"

    assert_equal "Passos:\n- item A\n- item B\n1. primeiro\n2. segundo", prompt_plain_text(html)
  end

  # Sem asserção de tempo (instável no CI): a medição antes e depois está no relatório da T23.
  test "B6: uma <ol> longa é numerada até o fim" do
    html = "<ol>#{(1..2_000).map { |i| "<li>item #{i}</li>" }.join}</ol>"

    lines = prompt_plain_text(html).split("\n")

    assert_equal 2_000, lines.size
    assert_equal "1. item 1", lines.first
    assert_equal "1000. item 1000", lines[999]
    assert_equal "2000. item 2000", lines.last
  end

  test "B6: listas aninhadas recomeçam a numeração, e só o <li> filho direto conta" do
    html = "<ol><li>a<ol><li>b</li><li>c</li></ol></li><ul><li>x</li></ul><li>d</li></ol>"

    assert_equal "1. a\n1. b\n2. c\n- x\n2. d", prompt_plain_text(html)
  end

  test "B6: <br> e parágrafo vazio viram quebras, sem linha em branco no começo e no fim" do
    html = "<p><br></p><p>a<br>b</p><p><br></p><p>c</p><p><br></p>"

    assert_equal "a\nb\n\nc", prompt_plain_text(html)
  end

  test "B6: espaços entre tags e dentro do texto se juntam como no navegador, e o &nbsp; fica" do
    html = "<p>  espaços   colapsados  </p>\n<ul>\n  <li> x </li>\n  <li>y</li>\n</ul>\n<p>&nbsp;&nbsp;recuo</p>"

    assert_equal "espaços colapsados\n- x\n- y\n  recuo", prompt_plain_text(html)
  end

  test "B6: as outras tags saem e as entidades são decodificadas" do
    html = "<p><strong>negrito</strong> e <em>itálico</em> &lt;tag&gt;</p>"

    assert_equal "negrito e itálico <tag>", prompt_plain_text(html)
  end

  # O editor atual (contenteditable) grava assim o texto "abc", Enter, "def", Enter, Enter, "ghi".
  test "B6: o <div> que o editor grava ao teclar Enter vira linha no texto e na tela" do
    html = "abc<div>def</div><div><br></div><div>ghi</div>"

    assert_equal "abc\ndef\n\nghi", prompt_plain_text(html)
    assert_equal "abc\ndef", prompt_plain_text("abc<div>def</div>")
    # O autor copia a partir do editor renderizado: a tela precisa manter os <div>, sem mostrar as tags.
    assert_equal html, render_prompt_rich_text(html)
    assert_equal "abc<div>def</div>", render_prompt_rich_text("abc<div>def</div>")
  end

  test "B6: uma linha só gravada pelo editor, sem tag e com entidades, copia o texto decodificado" do
    assert_equal "Tom & Jerry <b>  x", prompt_plain_text(EDITOR_SINGLE_LINE)
    assert_equal %(it's "x" A), prompt_plain_text("it&#39;s &quot;x&quot; &#x41;")
  end

  test "B6: uma linha só gravada pelo editor, sem tag e com entidades, aparece sem escapar de novo" do
    assert_equal %(<p class="rich-text-paragraph">#{EDITOR_SINGLE_LINE}</p>), render_prompt_rich_text(EDITOR_SINGLE_LINE)
  end

  test "B6: conteúdo antigo, em texto ou com marcação entre colchetes, mantém as linhas" do
    assert_equal %(Linha 1\nLinha 2 com <tag> & it's "x"), prompt_plain_text(%(Linha 1\r\nLinha 2 com <tag> & it's "x"))
    assert_equal "Passos\n1. abrir\n2. fechar", prompt_plain_text("[b]Passos[/b]\n[ol]\n1. abrir\n2. fechar\n[/ol]")
    assert_equal "Tom & Jerry", prompt_plain_text("[b]Tom & Jerry[/b]")
  end

  test "B6: no texto antigo de várias linhas, um &amp; é o que a pessoa digitou e continua literal" do
    content = "Linha 1 &amp; x\nLinha 2"

    assert_equal content, prompt_plain_text(content)
    assert_equal "Linha 1 &amp;amp; x<br>Linha 2", render_prompt_rich_text(content)
  end

  test "B6: conteúdo vazio vira texto vazio" do
    assert_equal "", prompt_plain_text(nil)
    assert_equal "", prompt_plain_text("<p><br></p>")
  end
end
