# Waitlist

A small self-hosted waitlist for one or more products: a form per product
(hosted, embeddable, or your own site posting JSON), double opt-in, referral
links that move people up the line, quiet spam refusal, branded emails, an
admin with counts, approval and CSV export, and an optional webhook that
runs when you approve someone. It keeps no IP addresses or cookies on public
pages. Rails 8, SQLite, Solid Queue inside Puma.

## Configure

Products live in a YAML file: `config/products.yml` is a documented
example; point `PRODUCTS_FILE` at your own. Each product sets its name,
sites, sender, optional questions, brand (logo, colours, fonts, legal
footer), and optionally:

- `notify`: who gets an email when someone confirms;
- `signup_experiments`: fixed experiment names, each with an ISO 8601
  `started_at`, an optional exclusive `ended_at`, and a list of `variants`.
  Set an end when replacing a test so later unattributed signups do not
  also enter its historical report. A new signup may submit an
  `experiment`/`variant` pair from that allowlist. It is saved with the
  signup, never changed by a repeat submission, included in CSV exports,
  and added to its browser's `Waitlist: Confirmed` event. The admin shows
  signed-up, confirmed and pending counts since the experiment started,
  plus unattributed entries. These are retained records across all statuses,
  independent of browser analytics and the people-list filters. Deletion and
  retention remove them from the report too. Update the product's privacy
  notice before enabling this;
- `signup_campaigns`: fixed campaign names, each with a list of `contents`
  (at most 64 characters each), for example `launch: { contents: [reel-a] }`.
  A new signup that arrives with a listed `utm_campaign`/`utm_content` pair
  (in the hosted form's address, or in the JSON a product site posts) saves
  both labels, never changed by a repeat submission and included in CSV
  exports. Unknown, incomplete or malformed labels are dropped. Update the
  product's privacy notice before enabling this;
- `on_approve`: a webhook called when you approve someone, with a Bearer
  token from a file. Its JSON answer must name an id (`id_field`); its other
  fields fill the approval email and are never stored. `sent_url` is told
  once that email went out (`app/models/approval_webhook.rb`);
- `approval_email`: a template file, a `Subject:` line then a small Markdown
  body with `{{variables}}`.
- `confirmation_reminders: true`: two confirmation reminders after one day
  and one week, cancelled on confirmation or leaving. The second is at least
  six days after the first. The confirmation window is normally 14 days,
  extended for late reminders; imported contacts retain their one-off email.
  See [the confirmation reminder contract](docs/adr/0006-two-confirmation-reminders.md).
- `approval_follow_up`: one or two ordered `steps`, each with `after_hours`
  (1..168), `template` and optional `variables`. Requires
  `on_approve.follow_up_url`. Each step checks eligibility before sending;
  a late first email preserves the configured gap before the second.
  See [the follow-up contract](docs/adr/0005-two-spaced-approval-follow-ups.md).
- `messages`: contact forms on the product's own site. `to` lists who gets
  each message, and `forms` names the forms that may send one, each with the
  title its email carries (`contact: Contact`). A message is emailed to every
  address in `to` and never stored. See
  [the message contract](docs/adr/0008-site-messages.md);
- `analytics`: cookieless counting with Plausible on the public pages
  (`plausible_script`, `page_url`). Events are reported under
  `page_url/form`, `/thanks` and `/confirmed`, never the page's own address
  or referrer, so no token or referral code leaves: a referral visit, a
  hosted-form signup, a confirmation (and whether a referral brought it),
  and the referral link copied. Nothing is counted in a frame.

Runtime settings are environment variables: `PUBLIC_HOST`,
`SECRET_KEY_BASE_FILE`, `ADMIN_PASSWORD_FILE`, `SMTP_ADDRESS`,
`SMTP_USERNAME_FILE`, `SMTP_PASSWORD_FILE` (mail is written to
`storage/mail` until all three are set), `PRODUCTS_FILE`, `ROOT_REDIRECT`.

SES feedback (optional): `SES_EVENTS_TOPIC_ARN` is the one SNS topic whose
signed messages `/hooks/ses_events` accepts (404 without it); the app confirms
that topic's subscription itself. `SES_CONFIGURATION_SET` makes every
email name that configuration set and carry a `product` tag, so its events
say which product sent it. Set it only after the configuration set exists:
SES refuses mail that names an unknown one, and the sending user's policy
must allow the configuration set too.

Counts to a log server (optional): with `OTEL_EXPORTER_OTLP_ENDPOINT` (an
OTLP/HTTP base such as `https://logs.example/ingest/otlp`) and
`SEQ_API_KEY_FILE` (sent as Seq's `X-Seq-ApiKey`), `MetricsJob` sends each
product's counts every ten minutes as OpenTelemetry gauges
(`app/models/metrics_report.rb`): people by status, source and referral,
signups and confirmations today, and invitations by state. Only counts and
fixed words leave, never an address, answer, code or time.
`OTEL_RESOURCE_ATTRIBUTES` names the service, environment and host.

## Endpoints

- `GET /p/PRODUCT` the hosted form (`?embed=1` to frame it, `?ref=CODE` for a
  referral); `POST /p/PRODUCT/signups` takes it, or JSON with `email`,
  `elapsed_ms` (how long your page was open), an empty `website`, and
  optional `answers`, `ref`, `experiment`, `variant`, `utm_campaign` and
  `utm_content`. Unknown or malformed experiment and campaign pairs are
  ignored. Without JavaScript, link to the hosted form.
- `POST /p/PRODUCT/messages` takes JSON from a contact form on one of the
  product's `allowed_origins`: `form` (one of the product's `messages.forms`),
  `email`, `elapsed_ms`, an empty `website`, and optional `name`, `subject`
  and `fields`, a list of `{ "label": ..., "value": ... }` in the order to
  show them (a value is text, or a list of texts). The owners get one email
  with the writer as Reply-To; nothing is stored or queued. It answers `202`
  `{"status": "sent"}` once the mail server has taken the email, `422` with
  `reason: "invalid"` and an `errors` object (`email`, `name`, `subject` or
  `fields`, each `blank`, `invalid`, `too_long` or `too_many`), `429` with
  `reason: "limited"` after eight messages in ten minutes from one address,
  `502` with `reason: "send"` when the mail server refuses, and `404` for a
  form the product doesn't list. Spam gets the `202` and no email.
- `/confirm/TOKEN`, `/leave/TOKEN` from the emails. `/leave/TOKEN` is also
  every email's `List-Unsubscribe` address, with RFC 8058 one-click
  (`List-Unsubscribe-Post`): a mail provider's POST leaves at once, with no
  session, CSRF token or "you've left" email. Only leaving with the page's
  button sends that email.
- `POST /hooks/ses_events` for Amazon SNS: SES bounces and complaints
  ([ADR 0007](docs/adr/0007-ses-feedback-and-one-click-unsubscribe.md)).
  A complaint or a permanent bounce deletes the signup and keeps the
  suppression digest, sending nothing; transient bounces are only logged.
- `/admin` (HTTP Basic, user `admin`).
- `/brands/PRODUCT/FILE` the brand folder's png, css, woff2 and txt files.

Spam is refused quietly (a normal answer, nothing stored or sent): a
honeypot (invisible_captcha), a 3-second minimum, plus an MX check with a
clear error and an in-memory rate limit. Each confirmed referral moves the
referrer up `places_per_referral` places.

`bin/getwaitlist-pull` and `bin/rails "getwaitlist:import[PRODUCT]"` move a
list from GetWaitlist, sending nothing; `getwaitlist:remind` sends imported
unconfirmed people one reminder. Add `"existing_user": true` to a row before
importing to mark an address that already has a login in the product; the
CSV export shows it.

## Develop

```sh
bin/setup --skip-server
bin/rails test
ADMIN_PASSWORD=dev bin/rails server   # mail goes to tmp/mails
```

A deployment keeps its products file, brand folders and Kamal config in its
own repository and layers them onto this image (`COPY` into `/rails/deploy`,
`PRODUCTS_FILE=/rails/deploy/products.yml`). Why it exists: [ADR 0001](docs/adr/0001-self-hosted-waitlist.md),
[ADR 0002](docs/adr/0002-generic-products-branded-emails.md),
[ADR 0004](docs/adr/0004-signup-experiment-attribution.md),
[ADR 0007](docs/adr/0007-ses-feedback-and-one-click-unsubscribe.md),
[ADR 0008](docs/adr/0008-site-messages.md).
