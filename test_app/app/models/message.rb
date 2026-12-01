class Message < ApplicationRecord
  belongs_to :user, optional: true

  syncs_to_dexie via: "message_channel"
  syncs_to_dexie via: "message_channel",
                 with: :custom_payload, table: "custom_messages"
  syncs_to_dexie via: "message_channel",
                 with: -> { { id: id, body: "#{body} [proc]" } }, table: "proc_messages"

  # Broadcast to the owner's private stream. The page subscribes to it with
  # the token returned by `user.to_stream_token`.
  syncs_to_dexie via: :user, table: "private_messages"

  def custom_payload
    { id: id, body: "#{body} [symbol]" }
  end
end
