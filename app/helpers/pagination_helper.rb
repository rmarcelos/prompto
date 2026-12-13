module PaginationHelper
  # Chaves que o url_for lê como opção (host, protocol, port, subdomain, domain, script_name, anchor,
  # only_path...), usa para escolher a rota (controller, action, format, use_route, _recall) ou põe na
  # URL junto com o host (user, password). Vindas da query string, mudavam para onde o link de página
  # leva: outro domínio, `javascript:` ou outra página do app (T3A). Elas não seguem para os links.
  PAGINATION_IGNORED_PARAMS = (
    ActionDispatch::Routing::RouteSet::RESERVED_OPTIONS + %i[controller action format use_route _recall user password]
  ).map(&:to_s).freeze

  # Link de uma página da lista atual: sempre só o caminho da rota atual. Os parâmetros da página
  # (filtros e busca) vão em `params:`, que o url_for só transforma em query string, sem ler nenhum
  # deles como opção; as chaves reservadas ainda são descartadas para nem aparecerem no link.
  def pagination_page_path(base_params, page)
    query = base_params.to_h.stringify_keys.except(*PAGINATION_IGNORED_PARAMS)
    url_for(only_path: true, params: query.merge("page" => page))
  end

  def pagination_page_series(pagination)
    total_pages = pagination[:total_pages].to_i
    current_page = pagination[:current_page].to_i
    return [ 1 ] if total_pages <= 1

    return [ 1, 2 ] if total_pages == 2

    window_start = if current_page <= 2
      2
    elsif current_page >= total_pages - 1
      [ total_pages - 2, 2 ].max
    else
      current_page
    end
    window_end = [ window_start + 1, total_pages - 1 ].min

    [ 1, *window_start.upto(window_end) ].uniq
  end
end
