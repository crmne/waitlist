# Pages anyone can open. They set no cookie (no session, no CSRF token: each
# write is authorised by an unguessable token in its URL, or is a signup
# that does nothing until confirmed by email).
class PublicController < ApplicationController
  skip_forgery_protection
  before_action :no_cookies

  layout "public"

  private

  def no_cookies
    request.session_options[:skip] = true
  end

  # Lets a script on one of the product's own sites read the JSON answer.
  def allow_cross_origin
    origin = request.headers["Origin"]
    return unless @product.allows_origin?(origin)
    response.headers["Access-Control-Allow-Origin"] = origin
    response.headers["Access-Control-Allow-Methods"] = "POST, OPTIONS"
    response.headers["Access-Control-Allow-Headers"] = "Content-Type, Accept"
    response.headers["Access-Control-Max-Age"] = "86400"
    response.headers["Vary"] = "Origin"
  end
end
