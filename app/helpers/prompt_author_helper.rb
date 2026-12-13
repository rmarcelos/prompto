module PromptAuthorHelper
  # S9: única fonte do nome do autor de um prompt nas telas (cards, editor, comentários do perfil).
  # Num prompt anônimo, quem não é o autor recebe só "Anônimo" (PromptPolicy#see_author?).
  # Prompt novo, ainda sem autor: quem está criando.
  def prompt_author_label(prompt, viewer)
    return t("prompts.card.footer.author_anonymous") unless PromptPolicy.new(viewer, prompt).see_author?

    (prompt.creator || viewer).name
  end

  # T16: o nome de quem comentou. O comentário do autor no próprio prompt anônimo aparece como "Autor do prompt" para
  # quem não pode ver o autor: o nome dele ali desfaria o anonimato.
  def comment_author_label(comment, viewer)
    prompt = comment.prompt
    return t("prompts.comment.prompt_author") if comment.creator_id == prompt.creator_id && !PromptPolicy.new(viewer, prompt).see_author?

    comment.creator.name
  end
end
