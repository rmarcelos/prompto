module PromptAuthorHelper
  # S9: única fonte do nome do autor de um prompt nas telas (cards, editor, comentários do perfil).
  # Num prompt anônimo, quem não é o autor recebe só "Anônimo" (PromptPolicy#see_author?).
  # Prompt novo, ainda sem autor: quem está criando.
  def prompt_author_label(prompt, viewer)
    return t("prompts.card.footer.author_anonymous") unless PromptPolicy.new(viewer, prompt).see_author?

    (prompt.creator || viewer).name
  end
end
