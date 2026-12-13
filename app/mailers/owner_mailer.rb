class OwnerMailer < ApplicationMailer
  def joined(signup)
    @signup = signup
    @product = signup.product
    @place = signup.place_in_line
    @waiting = @product.signups.waiting.count
    @admin_url = admin_product_url(@product, anchor: "signup-#{signup.id}")
    branded_mail to: @product.notify_address,
      subject: "#{@product.name} waitlist: #{signup.email} joined#{" (##{@place})" if @place}"
  end

  # A message from a contact form on the product's own site (SiteMessage).
  # Replying answers the person who wrote.
  def site_message(message)
    @message = message
    @product = message.product
    branded_mail to: @product.message_recipients, subject: message.mail_subject, reply_to: message.email
  end
end
