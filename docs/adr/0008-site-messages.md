# 0008: Messages from a product site's contact forms

Accepted, 2026-12-13.

A product site moving to static hosting has contact forms that must email
its owners. The waitlist already runs for that product's domain, with its
mail account, per-site CORS, spam refusal and rate limit, and without logs
or addresses kept. A second service for one endpoint would repeat all of it.

## Decision

A product opts in with `messages`: `to`, the addresses that get each
message, and `forms`, the names of the forms that may send one, each with
the title its email carries. `POST /p/PRODUCT/messages` takes JSON only,
from the product's `allowed_origins`: the form's name, the writer's email
(required), an optional name and subject, and `fields`, the site's own
ordered list of labels and values. A value is text or a list of texts.

The site owns its questions. The waitlist does not know them, so it shows
labels and values as sent, escaped, and limits them: 40 fields, 120
characters a label, 5,000 a value. Whatever a form computes from its
answers (a score, an outcome) arrives as one more field, and is the
browser's word: a visitor can send any text they like, to the owners only.

A message is not a signup. It is never saved, it gets no confirmation
email and it is not on any list. The email goes to every address in `to`,
from the product's sender, with the writer as Reply-To and no unsubscribe
link.

The email is sent inside the request, not by a job. A job would keep the
answers in the queue's database until it ran, and for longer when it
failed. Sending inline also lets the site tell the writer the truth: `202`
means the mail server took the email, `502` means it did not, and the site
can offer another way to write. The cost is a request that takes as long as
SMTP does, and a Puma thread held meanwhile; the rate limit (eight messages
in ten minutes from one address) and the low volume of contact forms keep
that small.

Spam is refused as for signups: a filled honeypot, or a form sent within
three seconds, is answered as sent and nothing goes out. The writer's
domain is not looked up, since a reply that bounces tells the owners the
same.

## Consequences

The owners' mailboxes are the only record of a message. If the email is
lost after the mail server accepts it, the message is lost. A product that
needs a record should store its own.

Anyone can post to the endpoint from outside a browser, where CORS does
not apply, and reach the owners' inboxes at the rate limit's pace. That is
what a contact form is. The addresses in `to` are fixed in the products
file, so the endpoint cannot be made to mail anyone else.

Without SMTP settings the app writes emails to `storage/mail`, messages
too. Configure SMTP before a product takes messages.
