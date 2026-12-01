require "application_system_test_case"

class PrivateStreamTest < ApplicationSystemTestCase
  setup do
    Message.delete_all
    User.delete_all
    @user = User.create!(name: "stream user")
    visit root_path(user_id: @user.id)
    assert_selector "h1", text: "Messages"
    # Wait until ActionCable is connected, then start from an empty Dexie table.
    assert_selector "body[data-dexie-connected='true']"
    page.execute_script("window.dexieDB.tables.forEach(t => t.clear())")
  end

  test "to_stream_token subscribes to a private stream end to end" do
    message = Message.create!(body: "Private hello", user: @user)

    # `private_messages` is only written by the user's private stream, so this
    # passes only if the token subscription succeeded.
    assert_selector "#private-messages p[data-id='#{message.id}']", text: "Private hello", wait: 10
  end
end
