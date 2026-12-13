require "test_helper"

class SiteMessagesTest < ActionDispatch::IntegrationTest
  ORIGIN = { "Origin" => "https://acme.example" }.freeze

  def payload(overrides = {})
    { form: "contact", elapsed_ms: 9000, website: "", email: " Ada@Example.com ", name: "Ada Lovelace", subject: "Analytical Engines Ltd",
      fields: [
        { label: "Team size", value: "11–50 engineers" },
        { label: "Tools in use", value: ["Claude Code", "Cursor"] },
        { label: "Hosting", value: "" },
        { label: "Anything else", value: "Two lines.\nThe second one." }
      ] }.merge(overrides)
  end

  def send_message(**overrides) = post("/p/acme/messages", params: payload(overrides), as: :json, headers: ORIGIN)

  test "a message goes to every owner as one email, replies go to the writer, and nothing is stored or queued" do
    assert_no_difference -> { Signup.count } do
      assert_no_enqueued_jobs { send_message }
    end
    assert_response :accepted
    assert_equal({ "status" => "sent" }, response.parsed_body)
    assert_equal "https://acme.example", response.headers["Access-Control-Allow-Origin"]
    assert_nil response.headers["Set-Cookie"]

    mail = ActionMailer::Base.deliveries.sole
    assert_equal ["founder@acme.example", "partner@acme.example"], mail.to
    assert_equal ["hello@acme.example"], mail.from
    assert_equal ["ada@example.com"], mail.reply_to
    assert_equal "Acme contact: Analytical Engines Ltd", mail.subject
    assert_nil mail["List-Unsubscribe"]

    text = mail.text_part.body.to_s
    assert_includes text, "Name: Ada Lovelace"
    assert_includes text, "Email: ada@example.com"
    assert_includes text, "Team size:\n11–50 engineers"
    assert_includes text, "Tools in use:\nClaude Code, Cursor"
    assert_includes text, "Hosting:\n(no answer)"
    assert_includes text, "Two lines.\nThe second one."
    html = mail.html_part.body.to_s
    assert_includes html, "Contact"
    assert_includes html, "11–50 engineers"
  end

  test "the subject falls back to the name, then the address, and names the form" do
    send_message(form: "check", subject: nil)
    assert_equal "Acme fit check: Ada Lovelace", ActionMailer::Base.deliveries.last.subject
    send_message(subject: " ", name: nil)
    assert_equal "Acme contact: ada@example.com", ActionMailer::Base.deliveries.last.subject
  end

  test "markup in an answer is escaped, and a line break can't add a header" do
    send_message(subject: "Hi\r\nBcc: x@example.net", fields: [{ label: "Note", value: "<script>alert(1)</script>" }])
    mail = ActionMailer::Base.deliveries.sole
    assert_equal "Acme contact: Hi Bcc: x@example.net", mail.subject
    assert_nil mail.bcc
    assert_includes mail.html_part.body.to_s, "&lt;script&gt;"
    assert_not_includes mail.html_part.body.to_s, "<script>"
  end

  test "a missing or malformed address, or an answer that is too long, is named and nothing is sent" do
    send_message(email: "")
    assert_response :unprocessable_content
    assert_equal({ "status" => "error", "reason" => "invalid", "errors" => { "email" => "blank" } }, response.parsed_body)
    send_message(email: "ada@example")
    assert_equal({ "email" => "invalid" }, response.parsed_body["errors"])
    send_message(name: "a" * 121, fields: [{ label: "Note", value: "a" * 5001 }])
    assert_equal({ "name" => "too_long", "fields" => "too_long" }, response.parsed_body["errors"])
    send_message(fields: Array.new(41) { |i| { label: "Q#{i}", value: "a" } })
    assert_equal({ "fields" => "too_many" }, response.parsed_body["errors"])
    assert_empty ActionMailer::Base.deliveries
  end

  test "fields that aren't a label with text are dropped" do
    send_message(fields: [{ label: "", value: "x" }, "nonsense", { label: "Kept", value: { a: 1 } }, { label: "List", value: [1, "one", " "] }])
    text = ActionMailer::Base.deliveries.sole.text_part.body.to_s
    assert_includes text, "Kept:\n(no answer)"
    assert_includes text, "List:\none"
    assert_not_includes text, "nonsense"
    send_message(fields: "nonsense")
    assert_response :accepted
  end

  test "an unknown form, or a product that takes no messages, is not found" do
    send_message(form: "newsletter")
    assert_response :not_found
    send_message(form: nil)
    assert_response :not_found
    post "/p/plain/messages", params: payload, as: :json
    assert_response :not_found
    assert_empty ActionMailer::Base.deliveries
  end

  test "the honeypot and a form sent too fast are answered as sent, with nothing sent" do
    send_message(website: "x")
    assert_equal({ "status" => "sent" }, response.parsed_body)
    send_message(elapsed_ms: 900)
    assert_response :accepted
    send_message(elapsed_ms: nil)
    assert_response :accepted
    assert_empty ActionMailer::Base.deliveries
  end

  test "more than eight messages in ten minutes from one address are refused, still with CORS" do
    8.times { send_message }
    assert_response :accepted
    send_message
    assert_response :too_many_requests
    assert_equal({ "status" => "error", "reason" => "limited" }, response.parsed_body)
    assert_equal "https://acme.example", response.headers["Access-Control-Allow-Origin"]
    assert_equal 8, ActionMailer::Base.deliveries.size
  end

  test "when the mail server refuses, the site is told and can say so" do
    failing = Class.new { def deliver_now = raise(Net::SMTPFatalError, "550 rejected") }.new
    OwnerMailer.define_singleton_method(:site_message) { |_message| failing }
    begin
      send_message
    ensure
      OwnerMailer.singleton_class.send(:remove_method, :site_message)
    end
    assert_response :bad_gateway
    assert_equal({ "status" => "error", "reason" => "send" }, response.parsed_body)
    assert_equal "https://acme.example", response.headers["Access-Control-Allow-Origin"]
  end

  test "the preflight answers the product's own site only" do
    process :options, "/p/acme/messages", headers: ORIGIN
    assert_response :no_content
    assert_equal "https://acme.example", response.headers["Access-Control-Allow-Origin"]
    process :options, "/p/acme/messages", headers: { "Origin" => "https://elsewhere.example" }
    assert_nil response.headers["Access-Control-Allow-Origin"]
  end
end

class MessagesConfigTest < ActiveSupport::TestCase
  test "messages needs addresses and named forms" do
    assert_equal ["founder@acme.example", "partner@acme.example"], acme.message_recipients
    assert_equal({ "contact" => "Contact", "check" => "Fit check" }, acme.message_forms)
    plain = Product.find_by!(slug: "plain")
    assert_empty plain.message_recipients
    assert_empty plain.message_forms

    [{ "to" => [], "forms" => { "contact" => "Contact" } }, { "to" => ["nobody"], "forms" => { "contact" => "Contact" } },
      { "to" => ["a@acme.example"] }, { "to" => ["a@acme.example"], "forms" => { "Bad Name" => "Contact" } }, "yes"].each do |messages|
      product = acme
      product.settings = product.settings.merge("messages" => messages)
      assert_not product.valid?, messages.inspect
    end
  end
end
