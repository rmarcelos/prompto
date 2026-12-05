# Cada ambiente tem o próprio seed em db/seeds/<ambiente>.rb.
# Em test não há seed: os testes usam fixtures, e o db:prepare roda este arquivo
# quando cria o banco de teste.
case Rails.env
when "development", "production"
  load Rails.root.join("db/seeds/#{Rails.env}.rb")
end
