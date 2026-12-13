Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  # Public: one form per product, as a page, a plain HTML form target or JSON.
  get "p/:product", to: "signups#new", as: :product_form
  post "p/:product/signups", to: "signups#create", as: :product_signups
  match "p/:product/signups", to: "signups#preflight", via: :options
  get "p/:product/thanks", to: "signups#thanks", as: :product_thanks

  # A product site's own contact forms: JSON in, one email to the owners,
  # nothing stored (MessagesController).
  post "p/:product/messages", to: "messages#create", as: :product_messages
  match "p/:product/messages", to: "messages#preflight", via: :options

  # Links from the confirmation email. GET only shows a button, so a mail
  # scanner that follows links can't confirm or delete anyone.
  get "confirm/:token", to: "confirmations#show", as: :confirmation
  post "confirm/:token", to: "confirmations#create"
  get "leave/:token", to: "leaves#show", as: :leave
  # Also the List-Unsubscribe address: a mail provider's RFC 8058 one-click
  # POST ("List-Unsubscribe=One-Click") leaves without a "you've left" email.
  post "leave/:token", to: "leaves#create"

  # Amazon SNS: SES bounces and complaints (Hooks::SesEventsController).
  post "hooks/ses_events", to: "hooks/ses_events#create", as: :ses_events_hook

  namespace :admin do
    root "products#index"
    resources :products, only: %i[index show], param: :slug do
      get :export, on: :member
    end
    resources :signups, only: :destroy do
      member do
        post :approve
        post :retry_approval
        get :delete, action: :confirm_delete
      end
    end
  end

  get "brands/:product/:file", to: "brands#show", as: :brand_file

  root to: redirect(ENV.fetch("ROOT_REDIRECT", "/up"))
end
