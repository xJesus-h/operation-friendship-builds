#!/usr/bin/env python3
"""Operation Friendship online relay: pairs two players by a 6-letter room code over WebSocket.

Python 3 standard library only (asyncio + a hand-written RFC 6455 server). It never looks inside game
data: after pairing, every BINARY message from one side goes verbatim to the other side.

Protocol (text JSON control messages, client -> relay):
    {"op":"host","v":1}                 -> {"op":"room","code":"K7Q2XP"}
    {"op":"join","code":"K7Q2XP","v":1} -> guest gets {"op":"joined"}, host gets {"op":"peer_joined"}
    a bad / full code or a full relay   -> {"op":"error","msg":"..."} and the socket is closed
relay -> the other side when one leaves: {"op":"peer_left"}. The guest may rejoin with the same code;
when the HOST leaves the room is gone (the guest gets peer_left, then is closed).

Run:  python3 of_relay.py [--host 127.0.0.1] [--port 8765]
"""
import argparse
import asyncio
import base64
import hashlib
import json
import logging
import secrets
import struct
import time

PROTO = 1
GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # no 0 / O / 1 / I
CODE_LEN = 6
MAX_ROOMS = 200
MAX_CONNS = 1000
MAX_CONNS_PER_IP = 16       # one player needs 1; a household or the role swap needs a few
MAX_ROOMS_PER_IP = 4
MAX_MSG = 4 * 1024 * 1024
ROOM_IDLE = 6 * 3600          # s without forwarded traffic before a room is closed
HELLO_TIMEOUT = 30.0          # s to send host / join after connecting
SEND_TIMEOUT = 30.0           # s a receiver may stall before it is dropped
PING_EVERY = 20.0             # keeps idle lobbies alive through proxies (nginx default read timeout 60 s)
RATE = 1024 * 1024            # bytes/s sustained per connection (a game needs ~200 KB/s at most)
BURST = 8 * 1024 * 1024       # token bucket size (>= MAX_MSG)
MSG_COST = 64                 # extra bytes charged per message, so floods of tiny messages are limited too

log = logging.getLogger("of-relay")


class ProtocolError(Exception):
    def __init__(self, code, reason):
        super().__init__(reason)
        self.code = code
        self.reason = reason


def unmask(data: bytes, key: bytes) -> bytes:
    n = len(data)
    if n == 0:
        return data
    k = (key * (n // 4 + 1))[:n]
    return (int.from_bytes(data, "little") ^ int.from_bytes(k, "little")).to_bytes(n, "little")


def frame(op: int, data: bytes = b"") -> bytes:
    n = len(data)
    if n < 126:
        head = struct.pack("!BB", 0x80 | op, n)
    elif n < 65536:
        head = struct.pack("!BBH", 0x80 | op, 126, n)
    else:
        head = struct.pack("!BBQ", 0x80 | op, 127, n)
    return head + data


class Room:
    def __init__(self, code, host):
        self.code = code
        self.host = host
        self.guest = None
        self.last = time.monotonic()


class Conn:
    def __init__(self, relay, reader, writer):
        self.relay = relay
        self.r = reader
        self.w = writer
        self.room = None
        self.role = ""
        self.closed = False
        self.ip = ""
        self.counted = False
        self.tokens = float(BURST)
        self.t = time.monotonic()

    def other(self):
        if self.room is None:
            return None
        return self.room.guest if self.role == "host" else self.room.host

    async def send(self, op: int, data: bytes = b"") -> None:
        if self.closed:
            return
        try:
            self.w.write(frame(op, data))
            await asyncio.wait_for(self.w.drain(), SEND_TIMEOUT)
        except (ConnectionError, asyncio.TimeoutError, RuntimeError):
            self.abort()

    async def send_json(self, obj) -> None:
        await self.send(1, json.dumps(obj).encode())

    async def close(self, code=1000, reason="") -> None:
        if self.closed:
            return
        await self.send(8, struct.pack("!H", code) + reason.encode()[:120])
        self.abort()

    def abort(self) -> None:
        if not self.closed:
            self.closed = True
            try:
                self.w.close()
            except Exception:
                pass

    async def throttle(self, n: int) -> None:
        now = time.monotonic()
        self.tokens = min(BURST, self.tokens + (now - self.t) * RATE)
        self.t = now
        self.tokens -= n + MSG_COST
        if self.tokens < 0:
            await asyncio.sleep(-self.tokens / RATE)   # back-pressure: stop reading this socket for a moment

    async def read_frame(self):
        h = await self.r.readexactly(2)
        fin, rsv, op = h[0] & 0x80, h[0] & 0x70, h[0] & 0x0F
        masked, n = h[1] & 0x80, h[1] & 0x7F
        if n == 126:
            n = struct.unpack("!H", await self.r.readexactly(2))[0]
        elif n == 127:
            n = struct.unpack("!Q", await self.r.readexactly(8))[0]
        if rsv:
            raise ProtocolError(1002, "reserved bits set")
        if not masked:
            raise ProtocolError(1002, "client frames must be masked")
        if op >= 8 and (n > 125 or not fin):
            raise ProtocolError(1002, "bad control frame")
        if op == 0 or not fin:
            raise ProtocolError(1003, "fragmented messages are not supported")
        if op not in (1, 2, 8, 9, 10):
            raise ProtocolError(1002, "unknown opcode")
        if n > MAX_MSG:
            raise ProtocolError(1009, "message too big")
        key = await self.r.readexactly(4)
        return op, unmask(await self.r.readexactly(n), key)


class Relay:
    def __init__(self):
        self.rooms = {}
        self.conns = set()
        self.per_ip = {}

    def rooms_of(self, ip: str) -> int:
        return sum(1 for r in self.rooms.values() if r.host.ip == ip)

    def new_code(self) -> str:
        while True:
            c = "".join(secrets.choice(ALPHABET) for _ in range(CODE_LEN))
            if c not in self.rooms:
                return c

    # ------------------------------------------------------------ connection
    async def handle(self, reader, writer) -> None:
        if len(self.conns) >= MAX_CONNS:
            writer.write(b"HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            writer.close()
            return
        c = Conn(self, reader, writer)
        self.conns.add(c)
        try:
            if not await self.handshake(c):
                return
            if self.per_ip.get(c.ip, 0) >= MAX_CONNS_PER_IP:
                log.info("connection refused: too many from one address")
                await c.close(1008, "too many connections")
                return
            self.per_ip[c.ip] = self.per_ip.get(c.ip, 0) + 1
            c.counted = True
            await self.serve(c)
        except (asyncio.IncompleteReadError, ConnectionError, asyncio.TimeoutError, asyncio.LimitOverrunError):
            pass
        except ProtocolError as e:
            await c.close(e.code, e.reason)
        except Exception:
            log.exception("unexpected error")
        finally:
            self.conns.discard(c)
            if c.counted:
                self.per_ip[c.ip] -= 1
                if self.per_ip[c.ip] <= 0:
                    del self.per_ip[c.ip]
            await self.leave(c)
            c.abort()

    async def handshake(self, c: Conn) -> bool:
        raw = await asyncio.wait_for(c.r.readuntil(b"\r\n\r\n"), 10.0)
        lines = raw.decode("latin-1").split("\r\n")
        hdr = {}
        for ln in lines[1:]:
            if ":" in ln:
                k, v = ln.split(":", 1)
                hdr[k.strip().lower()] = v.strip()
        if "websocket" not in hdr.get("upgrade", "").lower() or "sec-websocket-key" not in hdr:
            body = b"of-relay ok\n"
            status = b"200 OK" if lines[0].startswith("GET ") else b"400 Bad Request"
            c.w.write(b"HTTP/1.1 " + status + b"\r\nContent-Type: text/plain\r\nContent-Length: "
                      + str(len(body)).encode() + b"\r\nConnection: close\r\n\r\n" + body)
            await c.w.drain()
            return False
        # Behind Caddy/nginx the peer is the proxy; the real client is the last X-Forwarded-For hop
        # (the proxy appends it, so a client can't spoof that entry). Direct connections use the socket.
        fwd = hdr.get("x-forwarded-for", "").split(",")[-1].strip()
        peer = c.w.get_extra_info("peername")
        c.ip = fwd or (peer[0] if peer else "-")
        if hdr.get("sec-websocket-version") != "13":
            c.w.write(b"HTTP/1.1 426 Upgrade Required\r\nSec-WebSocket-Version: 13\r\nContent-Length: 0\r\n\r\n")
            await c.w.drain()
            return False
        accept = base64.b64encode(hashlib.sha1((hdr["sec-websocket-key"] + GUID).encode()).digest())
        c.w.write(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                  b"Sec-WebSocket-Accept: " + accept + b"\r\n\r\n")
        await c.w.drain()
        return True

    async def serve(self, c: Conn) -> None:
        while not c.closed:
            if c.room is None:
                op, data = await asyncio.wait_for(c.read_frame(), HELLO_TIMEOUT)
            else:
                op, data = await c.read_frame()
            if op == 8:
                code = data[:2] if len(data) >= 2 else struct.pack("!H", 1000)
                await c.send(8, code)
                return
            if op == 9:
                await c.send(10, data)
                continue
            if op == 10:
                continue
            await c.throttle(len(data))
            if op == 1:
                await self.on_text(c, data)
            else:
                o = c.other()
                if o is not None:          # binary before pairing is dropped
                    c.room.last = time.monotonic()
                    await o.send(2, data)

    async def on_text(self, c: Conn, data: bytes) -> None:
        try:
            msg = json.loads(data.decode("utf-8"))
        except ValueError:
            msg = None
        if not isinstance(msg, dict):
            await self.fail(c, "Bad message.")
            return
        op = msg.get("op")
        if op not in ("host", "join"):
            return                          # unknown ops are ignored (room for later versions)
        if c.room is not None:
            await c.send_json({"op": "error", "msg": "Already in a room."})
            return
        if msg.get("v") != PROTO:
            await self.fail(c, "This game version doesn't match the relay. Update the game.")
            return
        if op == "host":
            if self.rooms_of(c.ip) >= MAX_ROOMS_PER_IP:
                await self.fail(c, "Too many open rooms from your network. Close one and try again.")
                return
            if len(self.rooms) >= MAX_ROOMS:
                log.info("host refused: relay full (%d rooms)", len(self.rooms))
                await self.fail(c, "The online relay is full right now. Try again in a few minutes.")
                return
            room = Room(self.new_code(), c)
            self.rooms[room.code] = room
            c.room, c.role = room, "host"
            log.info("room %s opened (%d rooms)", room.code, len(self.rooms))
            await c.send_json({"op": "room", "code": room.code})
            return
        code = str(msg.get("code", "")).strip().upper()
        room = self.rooms.get(code)
        if room is None:
            log.info("join failed: no room %s", code[:CODE_LEN] or "-")
            await self.fail(c, "No room with code %s. Check the code with your friend." % code[:CODE_LEN])
            return
        if room.guest is not None:
            log.info("room %s join refused: full", code)
            await self.fail(c, "Room %s already has two players." % code)
            return
        room.guest = c
        room.last = time.monotonic()
        c.room, c.role = room, "guest"
        log.info("room %s guest joined", code)
        await c.send_json({"op": "joined"})
        await room.host.send_json({"op": "peer_joined"})

    async def fail(self, c: Conn, text: str) -> None:
        await c.send_json({"op": "error", "msg": text})
        await c.close(1000, "error")

    async def leave(self, c: Conn) -> None:
        room, c.room = c.room, None
        if room is None:
            return
        if c.role == "host":
            if self.rooms.get(room.code) is room:
                del self.rooms[room.code]
            g, room.guest = room.guest, None
            log.info("room %s closed: host left (%d rooms)", room.code, len(self.rooms))
            if g is not None:
                g.room = None
                await g.send_json({"op": "peer_left"})
                await g.close(1000, "room closed")
        elif room.guest is c:
            room.guest = None
            room.last = time.monotonic()
            log.info("room %s guest left", room.code)
            await room.host.send_json({"op": "peer_left"})

    # ------------------------------------------------------------ housekeeping
    async def keeper(self) -> None:
        while True:
            await asyncio.sleep(PING_EVERY)
            try:
                await self.sweep()
            except Exception:
                log.exception("keeper error")      # never let housekeeping die

    async def sweep(self) -> None:
        now = time.monotonic()
        for room in [r for r in self.rooms.values() if now - r.last > ROOM_IDLE]:
            log.info("room %s expired (idle)", room.code)
            self.rooms.pop(room.code, None)
            for c in (room.guest, room.host):
                if c is not None:            # in the background: a stalled socket can't hold up the sweep
                    asyncio.ensure_future(c.close(1001, "room expired"))
        for c in list(self.conns):
            if c.room is not None and not c.closed:
                try:
                    c.w.write(frame(9, b"k"))      # tiny; no drain, a stalled peer can't block this loop
                except Exception:
                    c.abort()


async def main(host: str, port: int) -> None:
    relay = Relay()
    server = await asyncio.start_server(relay.handle, host, port, limit=16384)
    log.info("of-relay listening on %s:%d", host, port)
    asyncio.get_running_loop().create_task(relay.keeper())
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="Operation Friendship WebSocket relay")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8765)
    a = ap.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    try:
        asyncio.run(main(a.host, a.port))
    except KeyboardInterrupt:
        pass
