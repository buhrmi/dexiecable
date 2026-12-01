class MessagesController < ApplicationController
  def index
    @messages = Message.all
    @dexie_stream = "message_channel"
    @dexie_private_stream = User.find_by(id: params[:user_id])&.to_stream_token
  end

  def create
    Message.create!(body: params[:body])
    head :ok
  end
end
