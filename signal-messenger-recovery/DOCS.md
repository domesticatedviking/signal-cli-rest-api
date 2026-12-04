# Signal Messenger (Recovery Key)

The Signal REST API used by Home Assistant's `signal_messenger` integration,
with a setup page that can:

- recover an existing Signal account with its **Account Key** and **Recovery Key**,
  including accounts that have no phone number;
- set the account's **profile name, about text and picture**;
- list the account's **contacts** and send a **test message**.

## Setting up an account

1. Start the add-on and click **Open Web UI** (or **Signal** in the sidebar).
2. Under **Recover an account with its Recovery Key**, enter the Account Key and the
   Recovery Key from Signal Android, then click **Recover account**.
   If Signal asks for a 6-digit code, enter it and click **Recover account** again.
3. Recovery doesn't restore the profile, so set the name and picture under **Profile**.

**Recovering an account makes this add-on the account's main device. Signal on the
phone that held the account is logged out.** Use an account set aside for Home Assistant.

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

- `mode`: `normal` (default), `native`, `json-rpc` or `json-rpc-native`.
  `json-rpc` keeps signal-cli running and receives messages continuously, but
  Home Assistant's `signal_messenger` integration can't receive messages in that mode.
- `log_level`: `debug`, `info`, `warn` or `error`. Recovery Keys, 6-digit codes and
  PINs are replaced with `***` in debug logs.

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

The REST API, including the setup page, has no login of its own. Through **Open Web UI**
it is protected by Home Assistant's login. The host port (8080) is off by default; if you
turn it on, anyone on your network can use the API.
