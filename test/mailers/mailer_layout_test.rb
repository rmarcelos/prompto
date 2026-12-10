require "test_helper"

class MailerLayoutTest < ActionMailer::TestCase
  # Ainda não há mailer na aplicação: este só existe para renderizar o layout "mailer".
  class LayoutProbeMailer < ApplicationMailer
    def probe
      mail(to: "destino@example.com", subject: "Teste") do |format|
        format.html { render html: "<p>corpo</p>".html_safe, layout: true }
      end
    end
  end

  test "B19: o layout de e-mail declara lang pt-BR no locale padrão" do
    assert_includes LayoutProbeMailer.probe.body.to_s, '<html lang="pt-BR">'
  end

  test "B19: o layout de e-mail declara lang en quando o locale é inglês" do
    body = I18n.with_locale(:en) { LayoutProbeMailer.probe.body.to_s }

    assert_includes body, '<html lang="en">'
  end
end
