class ApplicationController < ActionController::Base
  # A per-process random key: rate-limit buckets never hold an address, and
  # they expire from memory within the limit's window.
  ADDRESS_KEY = SecureRandom.bytes(32)

  private

  # The host's Caddy sets X-Forwarded-For to the client's address, and
  # kamal-proxy passes it on, so remote_ip names the client. A client's own
  # CF-Connecting-IP would be its claim, so it isn't read. The address is
  # hashed at once and never stored or logged.
  def client_bucket
    address = request.remote_ip
    OpenSSL::HMAC.hexdigest("SHA256", ADDRESS_KEY, address.to_s)[0, 32]
  end

  def find_product
    @product = Product.find_by(slug: params[:product]) or raise ActionController::RoutingError, "no such product"
  end
end
