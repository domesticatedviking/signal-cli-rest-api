# Signal Messenger (no phone required)

The Signal REST API used by Home Assistant's `signal_messenger` integration, for
Signal accounts that **don't need a phone number**. A setup page can:

- recover an existing Signal account with its **Account ID** (also called Account Key) and **Recovery Key**,
  including accounts that have no phone number;
- set the account's **profile name, about text and picture**;
- list the account's **contacts** and send a **test message**.

## Creating an account without a phone number

Signal lets you create an account without a phone number ("Signal Login"). At the time of
writing this is an **Android beta feature, for new accounts only, with a one-time fee
(reported as about US$3, paid through Google Pay)**. Check Signal's own article for the
current steps and conditions:
[Phone Numberless Registration for Android beta](https://support.signal.org/hc/en-us/articles/11197884108826-Phone-Numberless-Registration-for-Android-beta).
signal-cli can't create such an account itself (it can't make the payment), so you create it
in the Signal app and then move it to this add-on.

You need an Android device for that, but it doesn't have to be a phone: an Android emulator on
a Linux PC works too. This repository includes scripts that set one up:
[`tools/android-emulator`](https://github.com/domesticatedviking/signal-cli-rest-api/tree/recovery-key-and-setup-ui/tools/android-emulator).

1. **Get Signal's Android beta.** On a real device, join the beta from Signal's page in the
   Play Store. In the emulator, run `./android-emulator.sh`, sign in to the Play Store with a
   Google account, and join the beta there.
2. **Register without a phone number.** In Signal, start registration and choose the option to
   continue without a phone number, then pay the fee.
3. **Save the Account ID and Recovery Key.** Signal shows a 32-character **Account ID** (this
   add-on and signal-cli also call it the **Account Key**) and a 64-character **Recovery Key**.
   Keep both somewhere safe, such as a password manager. There's no phone number to fall back
   on: without them the account can't be recovered.
4. **Choose a username.** Without a phone number, a username is the only way people can find
   the account. You can also set or change it later on this add-on's setup page.
5. **Move the account to this add-on:** enter the Account ID and Recovery Key on the setup page
   (see below). This logs Signal out on the Android device. In the emulator that's expected:
   the account now lives in the add-on.

Things that may get in the way:

- Google Pay can refuse to work on devices it doesn't trust, which may include emulators. If
  the payment fails in the emulator, use a real Android device for step 2; the rest is the same.
- The beta may not be offered in every region.
- An existing account with a phone number can't be converted into one without.

## Setting up an account

1. Start the add-on and click **Open Web UI** (or **Signal** in the sidebar).
2. Under **Account**, enter the Account ID (Account Key) and the
   Recovery Key from Signal Android, then click **Recover account**.
   If Signal asks for a 6-digit code, enter it and click **Recover account** again.
3. Recovery doesn't restore the profile, so set the name and picture under **Profile**.

**Recovering an account makes this add-on the account's main device. Signal on the
phone that held the account is logged out.** Use an account set aside for Home Assistant.

## Username: how people reach the account

An account without a phone number is found by its **username** (for example `helper.42`).
The setup page shows it under **Username**, with its `https://signal.me/#eu/...` link and a
QR code. In Signal, people tap **New chat → Find by username** and enter it, or scan the QR
code; once they message the account, they appear under **Contacts**.

If the page says it doesn't know the username (for example because it wasn't copied over
during recovery, or you've forgotten it), set a new one there. Setting a username replaces
the old one, and old links and QR codes stop working.

The account can also message someone first by their username: put it (for example
`friend.07`) in the recipients of `POST /v2/send`.

The same information is available from the API:

- `GET /v1/accounts/<number>/username` returns `{"username": ..., "username_link": ...}`
- `GET /v1/accounts/<number>/username/qrcode` returns the QR code as a PNG
- `POST /v1/accounts/<number>/username` with `{"username": "helper"}` sets a new one

## Home Assistant configuration

```yaml
notify:
  - platform: signal_messenger
    name: signal
    url: "http://<hostname>:8080"
    number: "<Account Key or phone number>"
    recipients:
      - "<contact ID or phone number>"
```

`<hostname>` is shown on this add-on's **Info** page (for example `a1b2c3d4-signal-messenger-rk`).
The contact IDs are listed on the setup page under **Contacts**.

## Options

| Option | Values | Default | What it does |
| --- | --- | --- | --- |
| `network_access` | on, off | on | Whether devices on your network can use the API through the port under **Network** (8080 by default). Off: only Home Assistant, other add-ons and Open Web UI can use it; other devices get `403`. |
| `mode` | `normal`, `native`, `json-rpc`, `json-rpc-native` | `json-rpc` | How signal-cli is run. In `normal` and `native` it starts for each request; in `json-rpc` and `json-rpc-native` it keeps running and `/v1/receive/<number>` becomes a websocket. |
| `json_rpc_receive_mode` | `on-start`, `manual` | `manual` | `manual`: signal-cli only fetches messages while a client is connected to the receive websocket; messages sent while none is connected wait on Signal's servers and arrive when a client reconnects. `on-start`: signal-cli fetches all the time, and **messages that arrive while no client is connected are dropped**. |
| `json_rpc_trust_new_identities` | `on-first-use`, `always`, `never` | `on-first-use` | Whether a contact's new safety number is trusted automatically. `on-first-use` trusts the first one only, so a changed safety number isn't trusted silently. |
| `log_level` | `debug`, `info`, `warn`, `error` | `info` | How much is logged. Recovery Keys, 6-digit codes and PINs are shown as `***` even at `debug`. |

An option you clear isn't passed on, so the upstream default applies. The two `json_rpc_*`
options only apply in `json-rpc` and `json-rpc-native` mode and are ignored otherwise.
Restart the add-on after changing an option. The startup log shows the values in use, for example:

```
Signal add-on: MODE=json-rpc JSON_RPC_RECEIVE_MODE=manual ...
```

### Receiving messages

A program that receives messages by keeping a websocket open to
`ws://<host>:8080/v1/receive/<number>` needs `mode: json-rpc` with
`json_rpc_receive_mode: manual`. That way, messages sent while it is disconnected (for
example while it restarts) are delivered when it reconnects instead of being lost.
`<number>` is the account's phone number, or its Account Key if it has none.

In json-rpc mode, a plain HTTP `GET /v1/receive/<number>` (without a websocket upgrade)
returns an error. That's expected: receive through the websocket. For the same reason,
don't set up Home Assistant's `signal_messenger` integration to receive messages; use it
only to send.

## Data and backups

signal-cli's data is stored in this add-on's config folder, `/addon_configs/<slug>`
on the host (`/config` inside the add-on). It is kept across restarts and updates and
is included in Home Assistant backups. Anyone with that folder can use the account,
so treat backups accordingly.

To run signal-cli by hand:

```bash
docker exec -it -u signal-api <container> signal-cli --config /config -a <Account Key> listContacts
```

## Moving from another Signal add-on

Either recover the account again on the setup page (simplest), or stop both add-ons
and copy the old add-on's config folder contents (`data/` and so on) into this add-on's
config folder, then start this add-on.

## Security

**The API has no authentication.** Anyone who can reach its port can read this account's
incoming messages and send messages as this account.

- Through **Open Web UI** (ingress) it is protected by Home Assistant's login.
- The port is set to `8080` under **Network** on the Configuration tab, and the
  **Allow access from your network** option (`network_access`) is on, so devices on your
  network can use the API. If only Home Assistant uses it (the `notify` setup above), turn
  the option off: Home Assistant, other add-ons and Open Web UI keep working, and every other
  device gets `403 Forbidden`. Home Assistant's **Network** section can't have an on/off
  switch, which is why the switch is an option. Clearing the port field there also works:
  it stops the port being opened on the host at all.
- If devices do need the API, make sure only those devices can reach the port (for example
  with firewall rules or a separate network). Never forward it to the internet.
