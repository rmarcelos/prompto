require "test_helper"

# T1B: o system (dono do conteúdo de contas excluídas) é achado pelo e-mail User::SYSTEM_EMAIL. Sem a
# conta no banco, quem gravasse esse e-mail viraria o system e herdaria as próximas exclusões. O e-mail
# é reservado: só User.system_user (usado pelos seeds) o grava.
class UserSystemEmailTest < ActiveSupport::TestCase
  test "T1B: ninguém se cadastra com o e-mail do system, nem com outra caixa ou espaços" do
    [ User::SYSTEM_EMAIL, " System@App.Local ", "SYSTEM@APP.LOCAL" ].each do |email|
      user = User.new(email: email, name: "Impostor", role: "user", password: "123456", password_confirmation: "123456")

      assert_not user.valid?, "#{email.inspect} foi aceito"
      assert user.errors.of_kind?(:email, :taken), "#{email.inspect}: #{user.errors.full_messages.to_sentence}"
    end
  end

  test "T1B: ninguém troca o próprio e-mail para o do system" do
    user = User.create!(email: "t1b-troca-#{SecureRandom.hex(4)}@example.com", name: "Troca", role: "user",
                        password: "123456", password_confirmation: "123456")

    assert_not user.update(email: " SYSTEM@app.local")
    assert user.errors.of_kind?(:email, :taken)
    assert_not user.reload.system_user?
  end

  test "T1B: User.system_user cria a conta system, que continua editável pelo código" do
    system_user = User.system_user

    assert system_user.persisted?
    assert system_user.system_user?
    assert_equal system_user, User.system_user
    assert system_user.update(name: "System", password: SecureRandom.base58(24)), system_user.errors.full_messages.to_sentence
  end

  # Com a conta já criada, o erro é o mesmo de qualquer e-mail em uso (sem mensagem repetida).
  test "T1B: com o system criado, o e-mail dele dá um erro só" do
    User.system_user
    user = User.new(email: User::SYSTEM_EMAIL, name: "Impostor", role: "user", password: "123456", password_confirmation: "123456")

    assert_not user.valid?
    assert_equal 1, user.errors.where(:email, :taken).size
  end

  test "T1B: os seeds criam o system e podem rodar de novo" do
    with_env("SUPERADMIN_EMAIL" => "t1b-superadmin@example.com", "SUPERADMIN_PASSWORD" => "senha-superadmin-t1b") do
      2.times do
        load Rails.root.join("db/seeds/production.rb")
        load Rails.root.join("db/seeds/development.rb")
      end
    end

    system_user = User.find_by!(email: User::SYSTEM_EMAIL)
    assert_equal [ "System", "user" ], [ system_user.name, system_user.role ]
    assert_empty system_user.team_users
    assert_equal 1, User.where(email: User::SYSTEM_EMAIL).count
  end

  private

  def with_env(values)
    original = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    original.each { |key, value| ENV[key] = value }
  end
end
