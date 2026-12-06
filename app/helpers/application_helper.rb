module ApplicationHelper
  def user_initials(user, fallback: "US")
    user.name.to_s.split.map { |part| part.first }.join.first(2).to_s.upcase.presence || fallback
  end
end
