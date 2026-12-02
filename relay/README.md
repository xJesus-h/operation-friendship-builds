# of-relay — online play for Operation Friendship

Two players on different networks (home routers, CGNAT, mobile hotspots) can't reach each other directly.
Both games connect OUT to this relay over a WebSocket (`wss://chipanik.com/of-relay`); the host gets a
6-letter room code, the friend types it, and the relay forwards the game's binary messages between them.
No router setup for players. One Python file, standard library only, no data stored, no message contents logged.

## Run it locally

    python3 relay/of_relay.py                 # 127.0.0.1:8765
    python3 relay/of_relay.py --port 8799     # what the Godot --online-test uses
    python3 relay/test_relay.py               # unit tests

Then in the game: `-- --relay=ws://127.0.0.1:8765` (or `relay_url` in `user://settings.cfg`, section `[net]`).

## Protocol (v1)

| client sends | relay answers |
|---|---|
| `{"op":"host","v":1}` | `{"op":"room","code":"K7Q2XP"}` (alphabet without 0/O/1/I) |
| `{"op":"join","code":"K7Q2XP","v":1}` | guest: `{"op":"joined"}`, host: `{"op":"peer_joined"}` |
| bad code / room full / relay full / wrong version | `{"op":"error","msg":"..."}`, then close |

After pairing every BINARY message goes verbatim to the other side (the game frames them as
`[channel u8][transfer_mode u8][payload]`). When one side leaves the other gets `{"op":"peer_left"}`.
The guest may rejoin with the same code; when the host leaves, the room is gone.
Limits: 200 rooms (4 per address), 16 connections per address, 4 MB per message, ~1 MB/s per connection (back-pressure, not drops), rooms close after
6 h without traffic, 30 s to say host/join after connecting. The relay pings every 20 s so idle lobbies
survive proxies. A plain `GET` (no upgrade) answers `200 of-relay ok` (health check).

## Deploy on the chipanik.com server (OVH)

chipanik.com runs as Docker Compose with Caddy doing TLS (repo `xJesus-h/game`, branch `deploy/ovh-current`).
The relay is the `of-relay` service there (`of-relay/` holds a copy of `of_relay.py` + a Dockerfile) and Caddy
routes `/of-relay` to it. Deploy: Actions → **Deploy to OVH** → target `of-relay`.
Check: `curl -s https://chipanik.com/of-relay` prints `of-relay ok`.
When `of_relay.py` changes here, copy it into `of-relay/` in the game repo and redeploy.

`of-relay.service` is kept for running it on a plain systemd host behind nginx instead:

```nginx
# http { } context
map $http_upgrade $of_connection_upgrade { default upgrade; '' close; }
# server { } block
location /of-relay {
    proxy_pass http://127.0.0.1:8765;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $of_connection_upgrade;
    proxy_set_header X-Forwarded-For $remote_addr;
    proxy_read_timeout 3600s;
    proxy_buffering off;
}
```

Logs: `sudo docker compose logs -f of-relay` (systemd: `journalctl -u of-relay -f`) (one line per room event: opened / guest joined / guest left / closed / expired).
Updating restarts the relay and drops open rooms.
Firewall: nothing to open; players come in through 443.
Bandwidth: a game uses up to ~150 KB/s each way while the van watches CCTV (8 JPEG frames/s online).
