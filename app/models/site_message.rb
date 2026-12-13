# One message from a contact form on a product's own site: who wrote, and
# their answers as the site labelled them. Never saved: it is checked, sent
# to the product's owners as one email (OwnerMailer#site_message) and gone.
class SiteMessage
  include ActiveModel::Model
  include ActiveModel::Attributes

  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  MAX_FIELDS = 40
  MAX_LABEL = 120
  MAX_VALUE = 5000

  attribute :email, :string
  attribute :name, :string
  attribute :subject, :string
  attr_accessor :product, :form, :fields

  validates :email, presence: true, length: { maximum: 254 }, format: { with: EMAIL, allow_blank: true }
  validates :name, length: { maximum: 120 }
  validates :subject, length: { maximum: 160 }
  validate :fields_fit

  # `fields` is the site's own list of { label, value }; a value is text or
  # a list of texts (several choices). Anything else is dropped.
  def self.from(product:, form:, params:)
    new(product:, form:,
      email: line(params[:email]).downcase, name: line(params[:name]), subject: line(params[:subject]),
      fields: read_fields(params[:fields]))
  end

  def self.line(value) = value.is_a?(String) ? value.gsub(/\s+/, " ").strip : ""

  def self.read_fields(raw)
    return [] unless raw.is_a?(Array)
    raw.filter_map do |field|
      field = field.to_unsafe_h if field.respond_to?(:to_unsafe_h)
      next unless field.is_a?(Hash)
      label = line(field["label"])
      value = field["value"]
      value = value.grep(String).map(&:strip).reject(&:empty?).join(", ") if value.is_a?(Array)
      { label:, value: value.is_a?(String) ? value.strip : "" } if label.present?
    end
  end

  def title = product.message_forms.fetch(form)

  def mail_subject = "#{product.name} #{title.downcase_first}: #{subject.presence || name.presence || email}"

  # What the site's script gets back: one word per field that needs a fix.
  def problems
    errors.details.to_h { |field, details| [field, details.first[:error].to_s] }
  end

  private

  def fields_fit
    return errors.add(:fields, :too_many) if fields.size > MAX_FIELDS
    errors.add(:fields, :too_long) if fields.any? { |f| f[:label].length > MAX_LABEL || f[:value].length > MAX_VALUE }
  end
end
