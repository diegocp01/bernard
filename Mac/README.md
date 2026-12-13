# Run Bernard on an always-on Mac

Each person runs an independent server with their own API key and phone pairing token. The Mac runs the gateway after login. Only the computer building the iPhone app needs Xcode.

## Set it up with Codex on the iMac

Paste this prompt into Codex on the server Mac.

> Set up https://github.com/diegocp01/bernard on this Mac as my personal Bernard server only. Read Mac/README.md and review Mac/install.command before running it. Use the GitHub source ZIP if Git is missing. Do not install Xcode. Check that port 8000 is free and preserve any existing Bernard configuration. Run the installer in mock mode, verify the login agent and authenticated /usage, and make one mock /ask request. Keep the server on loopback. Help me connect this Mac and my iPhone privately using Tailscale Serve, check existing routes first, and never enable Funnel or open a public port. Give me the private HTTPS URL and show me how to transfer the pairing token locally without displaying it in chat. I will enter my own API key locally when ready. Keep secrets out of logs, Git, and chat. After I turn on live mode, restart the service and verify /usage without a paid request.

## Install manually

1. Download and expand the [source ZIP](https://github.com/diegocp01/bernard/archive/refs/heads/main.zip), or clone the repo. Open Terminal in the extracted folder.
2. Review and run the following command as your regular user. If macOS blocks an unrecognized download, inspect the script and use the normal macOS approval flow only if you trust it.

   ```sh
   ./Mac/install.command
   ```

   The installer checks the SHA-256 of a pinned [uv release](https://github.com/astral-sh/uv/releases/tag/0.13.12), installs managed Python with locked binary dependencies, and writes the server under `~/Library/Application Support/Bernard`. It installs a per-user login agent, starts it and checks the authenticated usage endpoint. The first install generates a private random token, uses mock responses and makes no paid requests. Rerunning updates code and preserves the installed `.env` and usage database.
3. Keep the Mac awake, logged in and connected. Locking the screen is fine. Check System Settings → Energy for sleep settings. After a restart, log in again. Allow Bernard's background item if macOS prompts you.
4. Install [Tailscale](https://tailscale.com/download) on your iPhone and Mac. Connect both to your own restricted private network. Confirm the CLI is available, then run `tailscale serve status`. If the default HTTPS route is already used, choose another unused port or hostname. On a fresh setup run

   ```sh
   tailscale serve --bg 8000
   tailscale serve status
   ```

   Follow any HTTPS setup prompts. Use the private URL shown by [Serve](https://tailscale.com/docs/reference/tailscale-cli/serve), e.g. `https://your-imac.your-network.ts.net`. Restrict reachability to your devices. Leave Funnel off. The local server listens only on 127.0.0.1. A trusted LAN certificate is another option in the [gateway guide](../Backend/README.md).
5. On your iPhone open Bernard → Settings. Enter the HTTPS address. On your Mac copy the token locally with the command below. It uses your clipboard and can sync to nearby Apple devices on the same account via Universal Clipboard. Paste it into the Bernard pairing field, then overwrite your clipboard. Never send the token in chat.

   ```sh
   sed -n 's/^BERNARD_TOKEN=//p' "$HOME/Library/Application Support/Bernard/.env" | tr -d '\n' | pbcopy
   ```

6. Use **Test connection & check usage**. Expect **Mock server**. Switch off **Offline demo**, save and submit sample text. Look for a `[Mock]` response from the Mac.
7. To activate paid requests, edit the **installed** settings file in Terminal.

   ```sh
   nano "$HOME/Library/Application Support/Bernard/.env"
   ```

   Set `OPENAI_API_KEY` using a [project key](https://platform.openai.com/api-keys), set `BERNARD_MODE=live` and review `BERNARD_DAILY_USD`. Save with Control-O, Return, Control-X. Restart with the command below. Test usage again and expect **Live server**. The limit is an estimate. Voice costs can exceed the reserve.

   ```sh
   launchctl kickstart -k "gui/$(id -u)/com.bernard.personal-server"
   ```

## Maintenance

- Check the process with `launchctl print "gui/$(id -u)/com.bernard.personal-server"`. If startup fails, stop the login agent, change to the installed directory and run `./.venv/bin/python server.py` to see errors.
- Stop the login agent with `launchctl bootout "gui/$(id -u)/com.bernard.personal-server"`. To uninstall, remove only `~/Library/LaunchAgents/com.bernard.personal-server.plist` and the installed Bernard folder in Finder. Disable only the Serve route created for Bernard. Revoke unused API keys.
- Never reuse another user's server token. If a pairing token leaks, replace it with a new random value in the installed file, restart and pair again.

## Temporary Wi-Fi server

On a Mac with [uv](https://docs.astral.sh/uv/getting-started/installation/), open **Mac/serve-local.command** from the checkout. This starts the server on the private IPv4 address of en0, port 8000. Use a trusted home Wi-Fi network. No router port forwarding, Tailscale, or system-wide certificate installation is needed. Keep the Mac awake. This mode reads the checkout's ignored `Backend/.env` and is independent of the login agent above. First run defaults to mock mode. For paid requests use the [live server settings](../Backend/README.md#connect-an-iphone) and restart.

1. After installing the app, put your iPhone and Mac on the same Wi-Fi. Enable [Universal Clipboard](https://support.apple.com/en-us/102430) on your own devices.
2. Open **Mac/copy-pairing.command**. The code includes the private server address, certificate fingerprint and app token. Keep it private. Never paste it in a chat or issue.
3. In Bernard → Settings, paste into **Bernard pairing token**. Check the automatically filled address and tap **Test connection & check usage**. Allow Local Network access when prompted. Confirm the expected mode, switch off **Offline demo**, then tap **Save**. Overwrite the clipboard.
4. Stop a foreground server with Control-C. If you started this checkout via a temporary launchctl job named `com.bernard.wifi-test`, stop it with `launchctl remove com.bernard.wifi-test`. Restart the command and pair again if the IP changes or the certificate renews. Keep the API key and pairing token separate. Rotate the server token if the pairing code is exposed.

The pairing code is kept in the shared Keychain. The client checks the pinned certificate against the configured IP and port and [evaluates server trust](https://developer.apple.com/documentation/security/preventing-insecure-network-connections). Standard HTTPS deployments keep their usual system trust settings.
