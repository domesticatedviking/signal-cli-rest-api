# Changelog

## 0.102.0-rk8

- The port under **Network** is now filled in with `8080` by default instead of being
  disabled.
- New option **Allow access from your network** (`network_access`, on by default). Turn it
  off to refuse requests from other devices (they get `403`) while Home Assistant, other
  add-ons and Open Web UI keep working.
- Updating from an earlier version: if Home Assistant saved the port as disabled, it keeps
  that setting. If the field is still empty after updating, enter `8080` and save.

## 0.102.0-rk7

- Docs: how to create a Signal account without a phone number and move it to the add-on.
- New `tools/android-emulator` scripts for running Signal Android in an emulator on Linux.
- Removed the emulator QR-camera script; it didn't work.
- The setup page calls the 32-character value "Account ID", as Signal does (also known as
  Account Key).

## 0.102.0-rk6

- Renamed to "Signal Messenger (no phone required)". The add-on's ID (`signal_messenger_rk`)
  and its data are unchanged, so this is a normal update.

## 0.102.0-rk5

- Contacts showed "(no name)": signal-cli's JSON output keeps the name in the contact's
  profile, which the API didn't read. `profile_name` in `GET /v1/contacts/<number>` is now
  filled from the profile's first and last name, and the setup page shows it (a nickname
  you gave the contact takes priority). The contact's username is shown when known.

## 0.102.0-rk4

- New options on the Configuration tab: `json_rpc_receive_mode` (default `manual`) and
  `json_rpc_trust_new_identities` (default `on-first-use`).
- `mode` now defaults to `json-rpc`, so `/v1/receive/<number>` is a websocket that streams
  messages as they arrive. If you saved the options before, your saved `mode` is kept.
- Options are only passed on when set; the JSON-RPC options are skipped outside json-rpc mode
  (the API won't start with them in normal mode).
- The startup log shows the effective `MODE` and `JSON_RPC_RECEIVE_MODE`.
- Profile: first name, last name, about text and about emoji can all be set. A blank last
  name removes the old one instead of keeping it.
- Profile updates in json-rpc mode now report signal-cli errors instead of always succeeding.
- Receive websocket: messages that waited on Signal's servers while no client was connected
  could be dropped right after reconnecting in `manual` mode. The API now listens before it
  subscribes.
- Username: the setup page shows the account's username, its signal.me link and a QR code,
  and can set a new username. New API endpoints: `GET /v1/accounts/<number>/username` and
  `GET /v1/accounts/<number>/username/qrcode`.
- The signal-cli data folder is unchanged.

## 0.102.0-rk3

- Updating or rebuilding the add-on now downloads the latest code instead of reusing the
  first download.

## 0.102.0-rk2

- Setup page goes through the steps in order and shows accounts correctly.

## 0.102.0-rk1

- First version: Recovery Key login, setup page, profile picture kept when only the name changes.
