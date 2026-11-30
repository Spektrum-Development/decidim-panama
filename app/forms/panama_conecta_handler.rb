# frozen_string_literal: true

class PanamaConectaHandler < Decidim::AuthorizationHandler
  validate :user_valid

  def name
    :panama_conecta_handler
  end

  def unique_id
    verification_marker
  end

  def to_partial_path
    "panama_conecta/form"
  end

  protected

  def verification_marker
    return unless user

    marker = user.extended_data.with_indifferent_access[:panama_conecta_marker]
    marker if marker.is_a?(String) && marker.match?(/\A[0-9a-f]{64}\z/)
  end

  def user_valid
    return if verification_marker.present?

    errors.add(:user, I18n.t("decidim.authorization_handlers.panama_conecta_handler.errors.not_found"))
  end
end
