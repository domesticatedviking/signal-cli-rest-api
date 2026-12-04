# Changelog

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
- The signal-cli data folder is unchanged.

## 0.102.0-rk3

- Updating or rebuilding the add-on now downloads the latest code instead of reusing the
  first download.

## 0.102.0-rk2

- Setup page goes through the steps in order and shows accounts correctly.

## 0.102.0-rk1

- First version: Recovery Key login, setup page, profile picture kept when only the name changes.
