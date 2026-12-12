require_relative "policy_test_case"

# D3: qualquer logado cria categoria pelo editor; admin e moderador gerenciam (listam na página de
# gestão, renomeiam, mesclam e excluem). O create? vale no CategoriesController (T30); o resto, na página de
# gestão "Categorias e etiquetas" (T32).
class CategoryPolicyTest < PolicyTestCase
  test "criar pelo editor e gerenciar na página de gestão" do
    category = create_category(actor(:comum))

    assert_permissions %i[new? create? index? edit? update? destroy? merge?],
      visitante: [ false, false, false, false, false, false, false ],
      comum:     [ true,  true,  false, false, false, false, false ],
      moderador: [ true,  true,  true,  true,  true,  true,  true  ],
      admin:     [ true,  true,  true,  true,  true,  true,  true  ] do |role|
      CategoryPolicy.new(actor(role), category)
    end
  end
end
