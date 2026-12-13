require_relative "policy_test_case"

# D3: mesmas regras das categorias. O create? vale no TagsController (T31); o resto, na página de gestão
# "Categorias e etiquetas" (T32).
class TagPolicyTest < PolicyTestCase
  test "criar pelo editor e gerenciar na página de gestão" do
    tag = Tag.create!(name: "etiqueta-politica-#{SecureRandom.hex(4)}", creator: actor(:comum), updater: actor(:comum))

    assert_permissions %i[new? create? index? edit? update? destroy? merge?],
      visitante: [ false, false, false, false, false, false, false ],
      comum:     [ true,  true,  false, false, false, false, false ],
      moderador: [ true,  true,  true,  true,  true,  true,  true  ],
      admin:     [ true,  true,  true,  true,  true,  true,  true  ] do |role|
      TagPolicy.new(actor(role), tag)
    end
  end
end
