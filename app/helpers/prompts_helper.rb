module PromptsHelper
  # Elementos que começam e terminam uma linha no texto puro (prompt_plain_text).
  PLAIN_TEXT_BLOCKS = %w[p div ul ol li].freeze
  # Entidade HTML nomeada comum ou numérica: é como o editor grava &, <, > e espaços seguidos.
  HTML_ENTITY = /&(?:amp|lt|gt|quot|nbsp|#\d+|#x\h+);/i

  def render_prompt_rich_text(content)
    render_rich_text_markup(content)
  end

  def render_comment_rich_text(content)
    render_rich_text_markup(content, allow_highlights: true)
  end

  # B6: o texto puro do prompt, que o usuário copia (card e editor) e que o card mostra. Regra:
  # - <p>, <div> e <br> viram quebra de linha;
  # - cada <li> vira uma linha com "- " ou, numa <ol>, com "1. ", "2. "...;
  # - as outras tags saem, as entidades são decodificadas e os espaços se juntam como no navegador
  #   (o &nbsp; fica como espaço);
  # - não sobram linhas em branco no começo nem no fim.
  # A mesma regra está em htmlToPlainText (app/views/prompts/_vue_app.html.erb), que copia o texto do
  # editor do autor: mude as duas juntas. A T76 (Lexxy) estende para títulos, código, citações e links.
  def prompt_plain_text(content)
    lines = [ [ "", +"" ] ]
    append_plain_text_children(Nokogiri::HTML5.fragment(legacy_markup_to_html(content.to_s)), lines)

    lines.map { |prefix, text| text.empty? ? "" : "#{prefix}#{text}".sub(/[ \t]+\z/, "") }
         .join("\n").gsub(/\A\n+|\n+\z/, "")
  end

  private

  def render_rich_text_markup(content, allow_highlights: false)
    source = content.to_s.gsub("\r\n", "\n")
    return "".html_safe if source.blank?

    normalized_html = legacy_markup_to_html(source)
    allowed_classes = %w[comment-highlight comment-highlight--green comment-highlight--yellow comment-highlight--red]
    # <div> é o que o editor grava quando o autor tecla Enter: sem ele, as linhas digitadas grudavam (T23).
    sanitized_html = sanitize(normalized_html, tags: %w[p br div strong em ul ol li mark], attributes: %w[class])
    sanitized_html = sanitized_html.gsub(/class="([^"]+)"/) do |match|
      classes = Regexp.last_match(1).split.select { |class_name| allowed_classes.include?(class_name) }
      classes.any? ? %(class="#{classes.join(' ')}") : ""
    end

    if sanitized_html.match?(%r{<(p|div|ul|ol|li|mark|strong|em|br)\b})
      sanitized_html.html_safe
    else
      simple_format(sanitized_html, { class: "rich-text-paragraph" }, sanitize: false)
    end
  end

  def legacy_markup_to_html(source)
    return source.to_s if rich_text_html?(source.to_s)

    html = ERB::Util.html_escape(source.to_s)
    html = html.gsub(/\[b\](.*?)\[\/b\]/m, '<strong>\\1</strong>')
    html = html.gsub(/\[i\](.*?)\[\/i\]/m, '<em>\\1</em>')
    html = html.gsub(/\[highlight-green\](.*?)\[\/highlight-green\]/m, '<mark class="comment-highlight comment-highlight--green">\\1</mark>')
    html = html.gsub(/\[highlight-yellow\](.*?)\[\/highlight-yellow\]/m, '<mark class="comment-highlight comment-highlight--yellow">\\1</mark>')
    html = html.gsub(/\[highlight-red\](.*?)\[\/highlight-red\]/m, '<mark class="comment-highlight comment-highlight--red">\\1</mark>')
    html = html.gsub(/\[ul\]\s*(.*?)\s*\[\/ul\]/m) { wrap_legacy_list(Regexp.last_match(1), ordered: false) }
    html = html.gsub(/\[ol\]\s*(.*?)\s*\[\/ol\]/m) { wrap_legacy_list(Regexp.last_match(1), ordered: true) }
    html.gsub("\n", "<br>")
  end

  # Já é HTML quando tem uma tag do editor, ou quando é uma linha só (sem \n cru) com entidade: o editor grava
  # uma linha digitada sem Enter como texto solto ("Tom &amp; Jerry&nbsp; x"). O texto antigo de várias linhas
  # sempre tem \n cru, e nele um "&amp;" é o que a pessoa digitou (T23).
  def rich_text_html?(source)
    source.match?(%r{</?(p|br|div|strong|em|ul|ol|li|mark)\b}i) || (!source.include?("\n") && source.match?(HTML_ENTITY))
  end

  def wrap_legacy_list(body, ordered: false)
    items = body.to_s.split("\n").map(&:strip).reject(&:blank?).map do |line|
      line.sub(/\A(?:[-*]|\d+[.)])\s*/, "")
    end
    return "" if items.empty?

    tag_name = ordered ? "ol" : "ul"
    "<#{tag_name}>#{items.map { |item| "<li>#{item}</li>" }.join}</#{tag_name}>"
  end

  # Cada linha é [prefixo, texto]. O prefixo ("- ", "1. ") só aparece se a linha tiver texto.
  def append_plain_text(node, lines, item_prefix = nil)
    if node.text?
      append_plain_text_words(node.content, lines.last)
    elsif node.element? && node.name == "br"
      lines << [ "", +"" ]
    elsif node.element?
      block = PLAIN_TEXT_BLOCKS.include?(node.name)
      start_plain_text_line(lines) if block
      lines.last[0] = item_prefix if item_prefix
      append_plain_text_children(node, lines)
      start_plain_text_line(lines) if block
    end
  end

  # Numera no próprio percurso (linear): só o <li> filho direto conta, e cada lista tem o seu contador,
  # então uma lista aninhada recomeça do 1.
  def append_plain_text_children(parent, lines)
    position = 0
    parent.children.each do |child|
      item = child.element? && child.name == "li"
      position += 1 if item
      append_plain_text(child, lines, item ? plain_text_item_prefix(parent, position) : nil)
    end
  end

  # Espaços, tabs e quebras do HTML viram um espaço só, e somem no começo da linha.
  def append_plain_text_words(text, line)
    words = text.gsub(/[ \t\n\r\f]+/, " ")
    words = words.delete_prefix(" ") if line[1].empty?
    line[1] << words.tr("\u00A0", " ")
  end

  def start_plain_text_line(lines)
    lines << [ "", +"" ] unless lines.last[1].empty?
  end

  def plain_text_item_prefix(list, position)
    list.name == "ol" ? "#{position}. " : "- "
  end
end
