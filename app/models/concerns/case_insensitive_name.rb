# D3 (B4): categorias (T30) e etiquetas (T31), que qualquer pessoa logada cria pelo editor. O nome é único sem
# diferenciar maiúsculas e minúsculas: aqui, na validação; no banco, no índice único em lower(name) de cada tabela.
# Quem inclui normaliza o nome (normalizes) e limita o tamanho.
module CaseInsensitiveName
  extend ActiveSupport::Concern

  included do
    # Único sem diferenciar maiúsculas e minúsculas; no banco, o índice único em lower(name).
    validates :name, presence: true, uniqueness: { case_sensitive: false }
  end

  class_methods do
    def find_by_name_ignoring_case(name)
      find_by("lower(name) = lower(?)", normalize_value_for(:name, name))
    end

    # D3: quem cria pelo editor recebe o registro que já existe com o mesmo nome (sem diferenciar maiúsculas e
    # minúsculas) em vez de um erro. Sem nome válido, devolve o registro não salvo, com os erros.
    def find_or_create_by_name(name, user:)
      find_by_name_ignoring_case(name) || create_unless_taken(name, user)
    end

    private

    # Outra pessoa pode gravar o mesmo nome entre a busca e a gravação. Quem chega depois recebe o existente, seja
    # a validação que barre (taken), seja o índice único (RecordNotUnique). O requires_new põe a gravação num
    # savepoint: dentro de uma transação de fora, o erro do índice desfaz só o savepoint, e a busca ainda roda.
    def create_unless_taken(name, user)
      record = transaction(requires_new: true) { create(name: name, creator: user, updater: user) }
      return record unless record.errors.of_kind?(:name, :taken)

      find_by_name_ignoring_case(name) || record
    rescue ActiveRecord::RecordNotUnique
      find_by_name_ignoring_case(name)
    end
  end
end
