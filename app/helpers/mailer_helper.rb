# frozen_string_literal: true

# Building blocks of the emails (layouts/mailer.html.erb). Email clients drop stylesheets and classes:
# everything is styled inline, here and nowhere else.
module MailerHelper
  EMAIL_GREEN = "#1F5C55"

  # A table cell carries the colour and the padding: Outlook ignores both on a link.
  def email_button(label, url)
    link = link_to(label, url, style: "display: inline-block; padding: 12px 20px; color: #ffffff; font-weight: bold; text-decoration: none;")
    tag.table(role: "presentation", cellpadding: 0, cellspacing: 0, style: "margin: 24px 0;") do
      tag.tr(tag.td(link, bgcolor: EMAIL_GREEN, style: "background: #{EMAIL_GREEN}; border-radius: 6px;"))
    end
  end

  def email_link(label, url)
    link_to(label, url, style: "color: #{EMAIL_GREEN};")
  end

  # Secondary text: validity of a link, « not you? »…
  def email_note(text = nil, &)
    tag.p(text || capture(&), style: "font-size: 14px; color: #4b5563;")
  end

  # Set apart from the text: a membership, a request, a message. `tone: :warning` for security alerts.
  def email_panel(tone: :info, &)
    background, border = { info: [ "#f0fdfa", EMAIL_GREEN ], warning: [ "#fffbeb", "#d97706" ] }.fetch(tone)
    tag.div(capture(&), style: "background: #{background}; border-left: 4px solid #{border}; padding: 12px 16px; margin: 16px 0;")
  end
end
