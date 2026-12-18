# frozen_string_literal: true

# The platform sets no preference, analytics or marketing cookies, so only the essential category is offered.
Decidim.consent_categories = [
  {
    slug: "essential",
    mandatory: true,
    items: [
      { type: "cookie", name: "_session_id" },
      { type: "cookie", name: Decidim.consent_cookie_name },
      { type: "cookie", name: "dbc_lang" },
      { type: "cookie", name: "dbc_signed_in" },
      { type: "local_storage", name: "pwaInstallPromptSeen" }
    ]
  }
]
