require "test_helper"

# Test model: `via:` is a Symbol that returns an array of recipients.
class ArrayViaMessage < ApplicationRecord
  self.table_name = "messages"

  syncs_to_dexie via: :recipients, only: [:create]

  attr_accessor :recipients
end

class ComputedPayloadMessage < ApplicationRecord
  self.table_name = "messages"

  syncs_to_dexie via: "computed_payload", only: [:update]

  def as_json_for_dexie
    super.merge(summary: body.upcase)
  end
end

# Test model: pushes an initial snapshot via the `subscribed_to` block macro.
class SubscribableMessage < ApplicationRecord
  self.table_name = "messages"

  class << self
    attr_accessor :last_subscription
  end

  subscribed_to do |channel, params|
    self.class.last_subscription = [channel, params]
    channel.table("messages").add(id: id, body: body)
  end
end

# Test model: overrides the instance method and calls `super`, so the
# registered blocks still run.
class OverridingSubscribableMessage < ApplicationRecord
  self.table_name = "messages"

  subscribed_to do |channel, _params|
    channel.table("from_blocks").add(id: id)
  end

  def subscribed_to(channel, params)
    channel.table("from_method").add(id: id)
    super
  end
end

class RecordingDexieChannel < DexieChannel
  # Public stream handler, evaluated in the channel's context.
  subscribed_to "feed" do |params|
    table("announcements").add(id: params["last_seq_id"])
  end
end

class DexieChannelTest < ActionCable::Channel::TestCase
  tests RecordingDexieChannel

  test "private streams run the subscribed_to blocks with the channel and params" do
    message = SubscribableMessage.create!(body: "hello")
    SubscribableMessage.last_subscription = nil

    token = RecordingDexieChannel.stream_token_for(message)

    subscribe
    perform :add_stream, stream: token, last_seq_id: 100

    channel, params = SubscribableMessage.last_subscription
    assert_same subscription, channel
    assert_equal 100, params["last_seq_id"]

    payload = transmissions.first
    assert_equal "messages", payload["table"]
    assert_equal :add, payload["ops"].first[:method]
  end

  test "an overridden subscribed_to can call super to run the registered blocks" do
    message = OverridingSubscribableMessage.create!(body: "hello")

    subscribe
    perform :add_stream, stream: RecordingDexieChannel.stream_token_for(message)

    assert_equal %w[from_method from_blocks], transmissions.map { |data| data["table"] }
  end

  test "expired stream tokens are rejected instead of falling back to a public stream" do
    message = SubscribableMessage.create!(body: "hello")
    SubscribableMessage.last_subscription = nil
    token = RecordingDexieChannel.stream_token_for(message, expires_at: 1.second.ago)

    subscribe
    perform :add_stream, stream: token

    assert_no_streams
    assert_nil SubscribableMessage.last_subscription
  end

  test "stream tokens for a deleted record are rejected" do
    message = SubscribableMessage.create!(body: "hello")
    SubscribableMessage.last_subscription = nil
    token = RecordingDexieChannel.stream_token_for(message)
    message.destroy

    subscribe
    perform :add_stream, stream: token

    assert_no_streams
    assert_nil SubscribableMessage.last_subscription
  end

  test "public streams run the handler registered with subscribed_to" do
    subscribe
    perform :add_stream, stream: "feed", last_seq_id: 200

    assert_has_stream RecordingDexieChannel.broadcasting_for("public:feed")

    payload = transmissions.first
    assert_equal "announcements", payload["table"]
    assert_equal [{ "id" => 200 }], payload["ops"].first[:params]
  end

  test "public streams without a registered handler are ignored" do
    subscribe
    perform :add_stream, stream: "unhandled", last_seq_id: 300

    assert_has_stream RecordingDexieChannel.broadcasting_for("public:unhandled")
    assert_empty transmissions
  end

  test "updates include computed serializer fields" do
    message = ComputedPayloadMessage.create!(body: "hello")
    stream = DexieChannel.broadcasting_for("public:computed_payload")

    message.update!(body: "updated")

    assert_broadcasts(stream, 1)
    payload = ActiveSupport::JSON.decode(broadcasts(stream).first)
    operation = payload.fetch("ops").first
    assert_equal "upsert", operation.fetch("method")
    assert_equal message.id, operation.fetch("params").first
    assert_equal "updated", operation.fetch("params").last.fetch("body")
    assert_equal "UPDATED", operation.fetch("params").last.fetch("summary")
    assert_equal message.created_at.as_json, operation.fetch("params").last.fetch("created_at")
  end

  test "syncs_to_dexie via: :recipients broadcasts to each recipient's stream" do
    recipient_a = Message.create!(body: "recipient a")
    recipient_b = Message.create!(body: "recipient b")

    record = ArrayViaMessage.new(body: "hello", recipients: [recipient_a, recipient_b])

    stream_a = DexieChannel.broadcasting_for(recipient_a)
    stream_b = DexieChannel.broadcasting_for(recipient_b)

    record.save!

    assert_broadcasts(stream_a, 1)
    assert_broadcasts(stream_b, 1)

    payload = ActiveSupport::JSON.decode(broadcasts(stream_a).first)
    assert_equal "messages", payload["table"]
    assert_equal "upsert", payload["ops"].first["method"]
    assert_equal record.id, payload["ops"].first["params"].first
  end
end
