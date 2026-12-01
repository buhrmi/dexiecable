require "test_helper"

class MessageTest < ActiveSupport::TestCase
  test "to_stream_token returns a signed token that resolves to the record" do
    message = Message.create!(body: "hello")

    token = message.to_stream_token

    assert_kind_of String, token
    assert_equal message, locate_stream_token(token)
  end

  test "to_stream_token does not expire by default" do
    message = Message.create!(body: "hello")
    token = message.to_stream_token

    travel 10.years do
      assert_equal message, locate_stream_token(token)
    end
  end

  test "to_stream_token accepts expires_in" do
    message = Message.create!(body: "hello")
    token = message.to_stream_token(expires_in: 1.hour)

    assert_equal message, locate_stream_token(token)

    travel 2.hours do
      assert_nil locate_stream_token(token)
    end
  end

  test "to_stream_token accepts expires_at" do
    message = Message.create!(body: "hello")
    token = message.to_stream_token(expires_at: 1.second.ago)

    assert_nil locate_stream_token(token)
  end

  test "to_stream_token is scoped to the DexieCable purpose" do
    message = Message.create!(body: "hello")
    token = message.to_stream_token

    assert_nil GlobalID::Locator.locate_signed(token, for: "some:other:purpose")
  end

  private

  def locate_stream_token(token)
    GlobalID::Locator.locate_signed(token, for: DexieCable::STREAM_TOKEN_PURPOSE)
  end
end
