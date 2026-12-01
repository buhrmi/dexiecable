# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## 4.0.0 - 2026-12-01

### Changed

- Moved stream token generation from the channel to the record: `record.to_stream_token` (with optional `expires_in:`/`expires_at:`) replaces `DexieChannel.stream_token_for(record)`, which has been removed. Tokens are channel-independent, so any channel that includes `DexieCable` accepts them; per-channel authorization belongs in `subscribed`.

## 3.0.1 - 2026-11-25

### Changed

- `syncs_to_dexie` now uses Dexie's `upsert` for both creates and updates instead of `add` and `update`. Creates are idempotent (a duplicate event patches the existing row instead of throwing `ConstraintError`), and updates materialize a row the client missed. The client falls back to `update` + `put` on Dexie versions before 4.2.1, where `upsert` does not exist.

### Fixed

- Computed values returned by a custom `as_json_for_dexie` (or `with:`) are no longer dropped on updates. The update payload used to be sliced to `saved_changes` keys; the full serialized record is now sent.

## 3.0.0 - 2026-10-02

### Changed

- Moved the `subscribed_to` hook from the channel to the record. Private streams now declare their initial snapshot with the class-level `subscribed_to` macro on the model, e.g. `subscribed_to do |channel, params| ... end`; the block is evaluated in the record's context and receives the channel and the params the client sent. The `subscribed_to(channel, params)` instance method still exists, runs the registered blocks, and can be overridden (calling `super` to keep them) to share or customise a snapshot.
- On `DexieChannel`, `subscribed_to` is now a class-level DSL that registers a handler for a public stream, e.g. `subscribed_to "feed" do |params| ... end`, evaluated in the channel's context.

## 2.0.2 - 2026-09-10

### Changed

- Reject signed stream tokens that no longer resolve (expired, or the record is gone) instead of falling back to a public stream. Plain strings are still treated as public stream names.

## 2.0.1 - 2026-09-06

### Changed

- Removed `subscription.addPublicStream()`/`removePublicStream()`; `addStream()` now accepts either a signed token or a plain string, falling back to a public stream when the token doesn't resolve.

## 2.0.0 - 2026-09-06

### Changed

- `DexieCable` is now a mixin: create your own `DexieChannel` with `include DexieCable`, then add custom actions and a `subscribed_to(record, params)` hook for initial data. The client `subscribe()` defaults to `"DexieChannel"` and accepts an optional channel name.
- Renamed `streams_via` to `syncs_to_dexie`, dropped the channel class argument, and renamed the `to:` option to `via:`.
- The client now uses Rails' own `@rails/actioncable` package instead of a bundled copy.

### Added

- Private streams: `DexieChannel.stream_token_for(target)` issues Rails signed IDs (configurable expiry, never expires by default); clients subscribe with `subscription.addStream(token)`.
- Public streams: string `via:` targets (e.g. `syncs_to_dexie via: "feed"`) are public and namespaced under `public:`; clients subscribe with `subscription.addStream("feed")` — a plain string falls back to a public stream.
- `subscription.addStream()` returns a function that removes the stream; `removeAllStreams()` stops every current stream.

### Removed

- Removed the bundled ActionCable client copy (`src/actioncable.js`).

## 1.0.0 - 2026-08-15

### Changed

- Renamed `streams_to_dexie` to `streams_via` and made the channel class a positional argument instead of the `via:` keyword.
- Made the `to` option optional — it now defaults to the record itself.

## 0.2.0

### Changed

- Renamed `syncs_to_dexie` to `streams_to_dexie`, reserving `syncs_to_dexie` for a future event-stream-based syncing method.
