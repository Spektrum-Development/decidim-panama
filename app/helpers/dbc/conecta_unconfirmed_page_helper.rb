# frozen_string_literal: true

module Dbc
  # Helpers for the "Check your email" page.
  module ConectaUnconfirmedPageHelper
    # Keeps the first letter of the name and of the domain, and the top-level domain: b***@e******.org.
    def masked_email(email)
      local, domain = email.split("@")
      name, tld = domain.to_s.split(/(?=\.[^.]*\z)/)
      "#{mask_email_part(local)}@#{mask_email_part(name)}#{tld}"
    end

    private

    def mask_email_part(text)
      text.to_s[0].to_s + ("*" * [text.to_s.size - 1, 1].max)
    end
  end
end
