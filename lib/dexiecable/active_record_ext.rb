# frozen_string_literal: true

module DexieCable
  module ActiveRecordExt
    extend ActiveSupport::Concern

    class_methods do
      # Declares that this model syncs changes to Dexie (IndexedDB) via
      # DexieChannel.
      #
      #   class Message < ApplicationRecord
      #     syncs_to_dexie via: :sender
      #     syncs_to_dexie via: "global_feed"
      #     syncs_to_dexie via: -> { conversation.users }
      #     syncs_to_dexie
      #   end
      #
      # @param via     [Proc, Symbol, String] A Proc evaluated in record
      #                  context, a Symbol to call via +send+, or a String
      #                  naming a public stream. Must return a single
      #                  recipient or collection of recipients. Defaults to
      #                  the record itself.
      # @param table   [String, Symbol, Proc] Override the Dexie table name
      #                 (defaults to the model's table_name). A Proc is
      #                 evaluated in the record's context.
      # @param only    [Array<Symbol>] Limit which lifecycle events sync.
      #                 Default: [:create, :update, :destroy].
      # @param with [Symbol, Proc] Method name or proc to use for
      #                 serializing records (defaults to :as_json_for_dexie).
      # @param if      [Symbol, Proc] Only sync if the given method or proc
      #                 returns truthy (evaluated in the record's context).
      # @param unless  [Symbol, Proc] Skip sync if the given method or proc
      #                 returns truthy (evaluated in the record's context).
      def syncs_to_dexie(via: nil, table: nil, only: nil, with: nil, **options)
        events     = Array(only || %i[create update destroy])
        conditions = options.slice(:if, :unless)
        serializer = with || :as_json_for_dexie

        @dexie_sync_configs ||= []
        @dexie_sync_configs << { via: via, table: table, only: events, with: serializer, **conditions }

        if events.include?(:destroy)
          before_destroy :dexie_sync_before_destroy

          after_commit on: :destroy, **conditions do
            resolve_channels(via).each do |channel|
              next unless channel
              channel.table(resolve_table(table)).delete(dexie_destroy_id)
            end
          end
        end

        if events.include?(:create)
          after_commit on: :create, **conditions do
            resolve_channels(via).each do |channel|
              next unless channel

              channel.table(resolve_table(table)).upsert(id, resolve(serializer))
            end
          end
        end

        if events.include?(:update)
          after_commit on: :update, **conditions do
            resolve_channels(via).each do |channel|
              next unless channel

              channel.table(resolve_table(table)).upsert(id, resolve(serializer))
            end
          end
        end
      end

      # Declares what to push to a single subscriber when they subscribe to
      # this record's stream, before any live mutation is delivered. The block
      # runs in the record's context and receives the channel and the params
      # sent by the client:
      #
      #   class User < ApplicationRecord
      #     subscribed_to do |channel, params|
      #       channel.table("notifications").bulkAdd(notifications.map(&:as_json_for_dexie))
      #     end
      #   end
      #
      # Declare it more than once to push several snapshots; blocks run in
      # declaration order.
      def subscribed_to(&block)
        raise ArgumentError, "subscribed_to requires a block" if block.nil?

        dexie_subscribed_to_blocks << block
      end

      # The blocks registered with +subscribed_to+, inherited from
      # superclasses.
      def dexie_subscribed_to_blocks
        @dexie_subscribed_to_blocks ||=
          if superclass.respond_to?(:dexie_subscribed_to_blocks)
            superclass.dexie_subscribed_to_blocks.dup
          else
            []
          end
      end
    end

    # Called when a client subscribes to this record's private stream. Runs
    # every block registered with the +subscribed_to+ macro in the record's
    # context. Override in your model for full control, calling +super+ if you
    # still want the registered blocks to run:
    #
    #   def subscribed_to(channel, params)
    #     channel.table("notifications").bulkAdd(notifications.map(&:as_json_for_dexie))
    #     super
    #   end
    def subscribed_to(channel, params)
      self.class.dexie_subscribed_to_blocks.each do |block|
        instance_exec(channel, params, &block)
      end
    end

    # Returns a signed token the client passes to +subscription.addStream+ to
    # receive this record's stream. Tokens never expire by default; pass
    # +expires_in:+ (a duration) or +expires_at:+ (a time) to limit their
    # lifetime.
    def to_stream_token(expires_at: nil, expires_in: nil)
      options = { for: STREAM_TOKEN_PURPOSE }

      if expires_at
        options[:expires_at] = expires_at
      elsif expires_in
        options[:expires_in] = expires_in
      else
        options[:expires_at] = nil # never expire
      end

      to_sgid_param(**options)
    end

    private

    def resolve_channels(via = nil)
      recipients = via ? resolve(via) : self
      Array(recipients).map { |r| DexieChannel[r] }
    end

    def resolve(val)
      case val
      when Proc   then instance_exec(&val)
      when Symbol then send(val)
      else val
      end
    end

    def resolve_table(table)
      case table
      when Proc   then instance_exec(&table).to_s
      when nil    then self.class.table_name
      else table.to_s
      end
    end

    # Override in your model to customise the payload synced to Dexie.
    def as_json_for_dexie
      as_json
    end

    def dexie_sync_before_destroy
      @dexie_destroy_id = id
    end

    def dexie_destroy_id
      @dexie_destroy_id
    end
  end
end
