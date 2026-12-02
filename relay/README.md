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
Limits: 200 rooms, 4 MB per message, ~1 MB/s per connection (back-pressure, not drops), rooms close after
6 h without traffic, 30 s to say host/join after connecting. The relay pings every 20 s so idle lobbies
survive proxies. A plain `GET` (no upgrade) answers `200 of-relay ok` (health check).

## Deploy on the chipanik.com server (OVH, nginx already serves the site with TLS)

    sudo mkdir -p /opt/of-relay
    sudo cp relay/of_relay.py /opt/of-relay/
    sudo cp relay/of-relay.service /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl enable --now of-relay
    systemctl status of-relay            # "of-relay listening on 127.0.0.1:8765"
    curl -s http://127.0.0.1:8765/       # of-relay ok

Add this inside the existing `server { listen 443 ssl; server_name chipanik.com; ... }` block
(the `map` goes once in the `http { }` context, e.g. in `/etc/nginx/conf.d/of-relay-map.conf`):

```nginx
# http { } context
map $http_upgrade $of_connection_upgrade {
    default upgrade;
    ''      close;
}

# server { } block of chipanik.com (443)
location /of-relay {
    proxy_pass http://127.0.0.1:8765;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $of_connection_upgrade;
    proxy_set_header Host $host;
    proxy_read_timeout 3600s;
    proxy_send_timeout 3600s;
    proxy_buffering off;
    client_max_body_size 5m;
}
```

    sudo nginx -t && sudo systemctl reload nginx
    curl -s https://chipanik.com/of-relay     # of-relay ok

Logs: `journalctl -u of-relay -f` (one line per room event: opened / guest joined / guest left / closed / expired).
Update: copy the new `of_relay.py` over and `sudo systemctl restart of-relay` (open rooms are dropped).
Firewall: nothing to open — the relay only listens on 127.0.0.1, players come in through 443.
Bandwidth: a game uses up to ~150 KB/s each way while the van watches CCTV (8 JPEG frames/s online).
