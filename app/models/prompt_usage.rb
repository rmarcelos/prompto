# Um uso é alguém copiar o texto de um prompt (T33, B7): no máximo 1 por pessoa por prompt por dia. O dia (used_on)
# é o do fuso do app (config.time_zone), e a chave primária (user_id, prompt_id, used_on) garante a regra no banco.
# Os usos alimentam o "usos" do perfil (uses_count, pelo counter_cache) e o ranking "mais usados".
class PromptUsage < ApplicationRecord
  belongs_to :prompt, counter_cache: :uses_count
  belongs_to :user

  attribute :used_on, :date, default: -> { Date.current }

  # Grava o uso de hoje e devolve true; devolve false, sem gravar, se a pessoa já usou o prompt hoje. O uses_count
  # sobe na mesma transação da gravação. Na corrida de dois cliques, os dois passam pelo exists?, e a chave primária
  # recusa o segundo create!: a savepoint (requires_new) desfaz só ele, sem derrubar uma transação de fora.
  def self.record!(prompt:, user:)
    used_on = Date.current
    return false if exists?(prompt:, user:, used_on:)

    transaction(requires_new: true) { create!(prompt:, user:, used_on:) }
    true
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
