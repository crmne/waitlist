require "net/smtp"

# A contact form on a product's own site posts its answers here as JSON, and
# the product's owners get them as one email, with the writer as Reply-To.
# Nothing is stored or queued: the email is sent while the site waits, so the
# site can say truthfully whether the message went out.
class MessagesController < PublicController
  before_action :find_product
  before_action :allow_cross_origin
  before_action :find_form, only: :create

  # As for signups: an HMAC of the address, in memory, gone in ten minutes.
  RATE_LIMIT_STORE = ActiveSupport::Cache::MemoryStore.new(size: 4.megabytes)
  rate_limit to: 8, within: 10.minutes, by: -> { client_bucket }, only: :create, store: RATE_LIMIT_STORE,
    with: -> { render json: { status: "error", reason: "limited" }, status: :too_many_requests }

  # Spam is answered as if it was sent (SignupsController does the same).
  invisible_captcha only: :create, honeypot: :website, timestamp_enabled: false, on_spam: :respond_with_success
  before_action :refuse_too_fast, only: :create

  DELIVERY_ERRORS = [Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError].freeze

  def create
    message = SiteMessage.from(product: @product, form: params[:form], params:)
    unless message.valid?
      return render json: { status: "error", reason: "invalid", errors: message.problems }, status: :unprocessable_content
    end
    OwnerMailer.site_message(message).deliver_now
    respond_with_success
  rescue *DELIVERY_ERRORS
    render json: { status: "error", reason: "send" }, status: :bad_gateway
  end

  def preflight = head(:no_content)

  private

  # Only a product that takes messages, and only its listed forms.
  def find_form
    known = params[:form].is_a?(String) && @product.message_forms.key?(params[:form]) && @product.message_recipients.any?
    raise ActionController::RoutingError, "no such form" unless known
  end

  def refuse_too_fast
    respond_with_success if SpamCheck.too_fast?(params)
  end

  def warn_spam(_message) = nil

  def respond_with_success = render(json: { status: "sent" }, status: :accepted)
end
