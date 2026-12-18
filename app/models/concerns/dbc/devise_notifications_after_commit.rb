# frozen_string_literal: true

module Dbc
  # Enqueues Devise emails after the transaction commits, as Devise recommends for queued delivery.
  module DeviseNotificationsAfterCommit
    private

    def send_devise_notification(notification, *)
      ActiveRecord.after_all_transactions_commit { super(notification, *) }
    end
  end
end
