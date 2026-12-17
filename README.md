# Bully Online Server

A Dockerized hosting setup for **Bully Online**, a multiplayer mod for Bully: Scholarship Edition (PC) built on [derpy's script server (DSS)](https://www.nexusmods.com/bullyscholarshipedition/mods/43). Scripts were created by Fat Pigeon Development.

> This project is not affiliated with or endorsed by Rockstar Games / Take-Two Interactive.

---

## Prerequisites for Users

- A copy of Bully: Scholarship Edition (PC) with [derpy's script loader (DSL)](https://www.nexusmods.com/bullyscholarshipedition/mods/43) installed (for connecting as a player)

---

## Configuration

Edit `dslconfig.ini` before building. The key settings to change:

```ini
server_name: My Server        # Name shown to players
server_info: Description here # Short description
server_players: 16            # Max player count
read_eula: true               # Must be true — see eula.txt
```

For a full breakdown of all options see `Manual.pdf`.

---

## Running the Server

**Build and start:**
```powershell
docker compose up --build
```

**Run in the background:**
```powershell
docker compose up --build -d
```

**Stop the server:**
```powershell
docker compose down
```

The server listens on port **17017** (TCP) by default. Make sure this port is open in your firewall. If you're using a VPS, no port forwarding is needed.

---

## Updating Configuration

`dslconfig.ini` is mounted from the host. Edit it and restart — no rebuild needed:

```powershell
# Edit dslconfig.ini, then:
docker compose restart
```

## Updating Scripts

The scripts provided are included in the Docker Image, so to update them you need to rebuild the image:

```powershell
docker compose up --build -d
```

The server browser's welcome bulletin is in `news.txt`; edit it to share current event details or tips, then rebuild the image.

---

## Accessing the Server Console

Attach to the running container to type server commands:
```powershell
docker attach bully-online
```

Detach without stopping the server with **Ctrl+P, Ctrl+Q**.

Useful console commands:
| Command | Description |
|---|---|
| `/help` | List all available commands |
| `/players` | List connected players |
| `/kick <name>` | Kick a player |
| `/account` | Manage player accounts |
| `/quit restart` | Restart the server |

---

## Connecting as a Player

Add the following launch options to Bully in Steam or the Rockstar Games Launcher:

```
--joinServerASAP <your-server-ip> --username YourName
```

**Steam:** Right-click Bully → Properties → Launch Options  
**Rockstar Games Launcher:** Settings → Bully → Launch Arguments  
**CD version:** Pass directly to `Bully.exe` e.g.,
```
Bully.exe --joinServerASAP <your-server-ip> --username YourName
```

See `BullyOnlineR4.pdf` for a full illustrated guide.

Finally, launch Bully with [derpy's script loader (DSL)](https://www.nexusmods.com/bullyscholarshipedition/mods/43) installed.

### Connection version errors

The bundled `derpy_script_server` executable is DSS version **14**. Use DSL version 14 on the client (and a launcher compatible with it). If the server says “Your version is not supported, please switch to version 14,” update the client-side DSL/launcher; changing the Bully Online scripts' `require_version: 12` entries does not fix that protocol-version mismatch.

The stability pass fixes several concrete script defects: race cleanup no longer terminates its own thread, late race events are ignored, Rat Wars validates projectile vectors and bounds its client effects, and ambient-ped population limits now use real array lengths. It also repairs sound-bank selection, chat/effect counters, and Rat Wars pickup selection. These reduce script errors and unbounded entity/effect growth; they cannot prevent crashes caused by the legacy game client, graphics drivers, or other installed mods.

---

## Enabling Accounts (Optional)

Accounts require an SSL certificate and a domain name pointed at your server. To enable:

1. Obtain an SSL certificate (recommended: [acme.sh](https://github.com/acmesh-official/acme.sh) on Linux)
2. Uncomment and fill in `ssl_key` + `ssl_chain`/`ssl_cert` in `dslconfig.ini`
3. Uncomment `signup_ip` and `signup_port` to enable the registration API
4. Rebuild the image

See `Manual.pdf` for the full account setup guide including nginx proxy configuration.

## JavaScript registration backend

The container now includes a Node.js backend for account registration:

- `GET /health` reports service availability.
- `POST /api/register` accepts `application/json` or `application/x-www-form-urlencoded`.
- `/register` is a Discord slash command that opens a private registration modal.
- The backend forwards registrations to DSS over `https://127.0.0.1:17018/signup`.
- Discord-to-game-account mappings are persisted in `data/accounts-map.json`.

### Checking for updates

From a Git checkout with Node.js 22+ and Git installed, run:

```bash
npm run check-updates
```

The checker compares the checked-out commit with `main` on `whiterose2251/BullyOnline` using GitHub's compare API. It only reports available updates; it never replaces files or restarts a live server. After reviewing/updating the checkout, rebuild with `docker compose up --build -d`. `BULLY_ONLINE_REPOSITORY`, `BULLY_ONLINE_BRANCH`, and `BULLY_ONLINE_REVISION` can override the default repo, branch, and checked-out SHA.

Example JSON registration request:

```bash
curl -X POST http://localhost:3000/api/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"Player1","password":"a-strong-password","confirm":"a-strong-password"}'
```

### Discord setup

1. Create a Discord application and bot, then invite the bot with the `applications.commands` scope.
2. Copy `.env.example` to `.env`.
3. Set `DISCORD_TOKEN` and `DISCORD_APPLICATION_ID`.
4. Set `DISCORD_GUILD_ID` for a fast guild command update, or leave it empty for a global command.
5. Optionally set `DISCORD_ALLOWED_ROLE_IDS` to a comma-separated allowlist.
6. Start the stack with `docker compose up --build -d`.

The bot only stores the Discord-to-game username mapping. Passwords are submitted directly to DSS and are not written to disk.

The HTTP registration endpoint is bound to `127.0.0.1:3000` on the host so passwords are not sent over public plain HTTP. If you also use `/api/register`, put a TLS reverse proxy in front of it and proxy to the loopback endpoint. Do not expose port 3000 directly to the internet.

### Account TLS setup

DSS account registration requires SSL. Place PEM files in `./certs`, create `./dslconfig.ini` from `sample.dslconfig.ini`, and uncomment the matching SSL settings. The Node backend verifies DSS's TLS certificate; set `ACCOUNT_API_TLS_SERVERNAME` in `.env` to the certificate's DNS name when the API is reached through `127.0.0.1`. For a private CA, mount the CA file under `./certs` and set `ACCOUNT_API_CA_FILE` to its path inside the container.

```ini
ssl_chain: /server/certs/server-fullchain.pem
# ssl_cert and ssl_chain cannot both be enabled.
ssl_key: /server/certs/server-key.pem
signup_ip: 127.0.0.1
signup_port: 17018
account_only: false
```


## Credits

- [snowgooble](https://www.nexusmods.com/profile/snowgooble) for making [derby's script loader](https://www.nexusmods.com/bullyscholarshipedition/mods/43).

- Fat Pigeon Development for creating the initial Bully Online mod.