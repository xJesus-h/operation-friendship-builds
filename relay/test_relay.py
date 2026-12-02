#!/usr/bin/env python3
"""Unit tests for of_relay.py (stdlib unittest + a tiny blocking WebSocket client).   python3 test_relay.py"""
import asyncio
import base64
import json
import os
import socket
import struct
import sys
import threading
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import of_relay  # noqa: E402


class Client:
    """Minimal RFC 6455 client: masked frames, text / binary / ping / close."""

    def __init__(self, port, xff=None):
        self.s = socket.create_connection(("127.0.0.1", port), timeout=5)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall(("GET /of-relay HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                        "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n%s\r\n"
                        % (key, "X-Forwarded-For: %s\r\n" % xff if xff else "")).encode())
        resp = b""
        while b"\r\n\r\n" not in resp:
            resp += self.s.recv(1)
        assert resp.startswith(b"HTTP/1.1 101"), resp
        self.closed = False

    def send(self, op, data):
        n = len(data)
        if n < 126:
            h = struct.pack("!BB", 0x80 | op, 0x80 | n)
        elif n < 65536:
            h = struct.pack("!BBH", 0x80 | op, 0x80 | 126, n)
        else:
            h = struct.pack("!BBQ", 0x80 | op, 0x80 | 127, n)
        key = os.urandom(4)
        self.s.sendall(h + key + of_relay.unmask(data, key))

    def raw(self, b):
        self.s.sendall(b)

    def send_json(self, o):
        self.send(1, json.dumps(o).encode())

    def _read(self, n):
        b = b""
        while len(b) < n:
            chunk = self.s.recv(n - len(b))
            if not chunk:
                raise EOFError
            b += chunk
        return b

    def recv(self):
        """Next data/close frame (pings are answered and skipped). Returns (op, data)."""
        while True:
            h = self._read(2)
            op, n = h[0] & 0x0F, h[1] & 0x7F
            if n == 126:
                n = struct.unpack("!H", self._read(2))[0]
            elif n == 127:
                n = struct.unpack("!Q", self._read(8))[0]
            data = self._read(n)
            if op == 9:
                self.send(10, data)
                continue
            return op, data

    def recv_json(self):
        op, data = self.recv()
        assert op == 1, (op, data)
        return json.loads(data)

    def expect_closed(self):
        op, data = self.recv()
        while op != 8:
            op, data = self.recv()
        return struct.unpack("!H", data[:2])[0] if len(data) >= 2 else 1005

    def close(self):
        if not self.closed:
            self.closed = True
            try:
                self.send(8, struct.pack("!H", 1000))
            except OSError:
                pass
            self.s.close()


class RelayTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.loop = asyncio.new_event_loop()
        cls.relay = of_relay.Relay()
        ready = threading.Event()

        def run():
            asyncio.set_event_loop(cls.loop)
            srv = cls.loop.run_until_complete(asyncio.start_server(cls.relay.handle, "127.0.0.1", 0))
            cls.port = srv.sockets[0].getsockname()[1]
            ready.set()
            cls.loop.run_forever()

        threading.Thread(target=run, daemon=True).start()
        ready.wait(5)

    def host(self):
        h = Client(self.port)
        h.send_json({"op": "host", "v": 1})
        r = h.recv_json()
        self.assertEqual(r["op"], "room")
        return h, r["code"]

    def join(self, code):
        g = Client(self.port)
        g.send_json({"op": "join", "code": code, "v": 1})
        return g

    def pair(self):
        h, code = self.host()
        g = self.join(code)
        self.assertEqual(g.recv_json(), {"op": "joined"})
        self.assertEqual(h.recv_json(), {"op": "peer_joined"})
        return h, g, code

    def test_code_format(self):
        h, code = self.host()
        self.assertEqual(len(code), 6)
        self.assertTrue(all(ch in of_relay.ALPHABET for ch in code))
        self.assertFalse(set(code) & set("0O1I"))
        h.close()

    def test_pair_and_forward_both_ways(self):
        h, g, _ = self.pair()
        h.send(2, b"\x00\x02hello van")
        self.assertEqual(g.recv(), (2, b"\x00\x02hello van"))
        g.send(2, b"\x00\x02hello agent")
        self.assertEqual(h.recv(), (2, b"\x00\x02hello agent"))
        big = os.urandom(300 * 1024)               # a few hundred KB (64-bit length path)
        h.send(2, big)
        self.assertEqual(g.recv(), (2, big))
        mid = os.urandom(1000)                     # 16-bit length path
        g.send(2, mid)
        self.assertEqual(h.recv(), (2, mid))
        g.send(9, b"p")                            # ping -> pong
        self.assertEqual(g.recv(), (10, b"p"))
        h.close()
        g.close()

    def test_case_insensitive_code(self):
        h, code = self.host()
        g = self.join(code.lower())
        self.assertEqual(g.recv_json(), {"op": "joined"})
        h.close()
        g.close()

    def test_bad_code(self):
        g = self.join("ZZZZZ2")
        r = g.recv_json()
        self.assertEqual(r["op"], "error")
        self.assertIn("No room", r["msg"])
        self.assertEqual(g.expect_closed(), 1000)
        g.close()

    def test_room_full(self):
        h, g, code = self.pair()
        g2 = self.join(code)
        r = g2.recv_json()
        self.assertEqual(r["op"], "error")
        self.assertIn("two players", r["msg"])
        g2.close()
        h.close()
        g.close()

    def test_version_mismatch(self):
        c = Client(self.port)
        c.send_json({"op": "host", "v": 99})
        self.assertEqual(c.recv_json()["op"], "error")
        c.close()

    def test_guest_rejoin(self):
        h, g, code = self.pair()
        g.close()
        self.assertEqual(h.recv_json(), {"op": "peer_left"})
        self.assertIn(code, self.relay.rooms)        # the host keeps the room
        g2 = self.join(code)
        self.assertEqual(g2.recv_json(), {"op": "joined"})
        self.assertEqual(h.recv_json(), {"op": "peer_joined"})
        g2.send(2, b"\x01\x00again")
        self.assertEqual(h.recv(), (2, b"\x01\x00again"))
        h.close()
        g2.close()

    def test_host_leave(self):
        h, g, code = self.pair()
        h.close()
        self.assertEqual(g.recv_json(), {"op": "peer_left"})
        g.expect_closed()
        g.close()
        time.sleep(0.1)
        self.assertNotIn(code, self.relay.rooms)     # the room dies with its host
        g3 = self.join(code)
        self.assertEqual(g3.recv_json()["op"], "error")
        g3.close()

    def test_binary_before_pairing_dropped(self):
        h, code = self.host()
        h.send(2, b"nobody hears this")
        g = self.join(code)
        self.assertEqual(g.recv_json(), {"op": "joined"})
        self.assertEqual(h.recv_json(), {"op": "peer_joined"})
        h.close()
        g.close()

    def test_unmasked_and_fragmented_frames_close(self):
        c = Client(self.port)
        c.raw(struct.pack("!BB", 0x82, 3) + b"abc")          # unmasked client frame
        self.assertEqual(c.expect_closed(), 1002)
        c.close()
        h, g, _ = self.pair()
        key = b"\x01\x02\x03\x04"
        h.raw(struct.pack("!BB", 0x02, 0x83) + key + of_relay.unmask(b"abc", key))   # FIN=0
        self.assertEqual(h.expect_closed(), 1003)
        self.assertEqual(g.recv_json(), {"op": "peer_left"})
        h.close()
        g.close()

    def test_too_big(self):
        h, g, _ = self.pair()
        h.raw(struct.pack("!BBQ", 0x82, 0xFF, of_relay.MAX_MSG + 1) + b"\x00\x00\x00\x00")
        self.assertEqual(h.expect_closed(), 1009)
        h.close()
        g.close()

    def test_health_check(self):
        s = socket.create_connection(("127.0.0.1", self.port), timeout=5)
        s.sendall(b"GET / HTTP/1.1\r\nHost: x\r\n\r\n")
        self.assertTrue(s.recv(100).startswith(b"HTTP/1.1 200"))
        s.close()

    def test_max_rooms(self):
        old = of_relay.MAX_ROOMS
        of_relay.MAX_ROOMS = len(self.relay.rooms) + 1
        try:
            h, _ = self.host()
            c = Client(self.port)
            c.send_json({"op": "host", "v": 1})
            r = c.recv_json()
            self.assertEqual(r["op"], "error")
            self.assertIn("full", r["msg"])
            c.close()
            h.close()
        finally:
            of_relay.MAX_ROOMS = old

    def test_rooms_per_ip(self):
        hosts = []
        for _ in range(of_relay.MAX_ROOMS_PER_IP):
            c = Client(self.port, xff="1.2.3.4, 203.0.113.9")
            c.send_json({"op": "host", "v": 1})
            self.assertEqual(c.recv_json()["op"], "room")
            hosts.append(c)
        c = Client(self.port, xff="203.0.113.9")
        c.send_json({"op": "host", "v": 1})
        r = c.recv_json()
        self.assertEqual(r["op"], "error")
        self.assertIn("Too many", r["msg"])
        c.close()
        other = Client(self.port, xff="198.51.100.7")      # a different address is unaffected
        other.send_json({"op": "host", "v": 1})
        self.assertEqual(other.recv_json()["op"], "room")
        for h in hosts + [other]:
            h.close()

    def test_conns_per_ip(self):
        cs = [Client(self.port, xff="192.0.2.50") for _ in range(of_relay.MAX_CONNS_PER_IP)]
        extra = Client(self.port, xff="192.0.2.50")
        op, data = extra.recv()
        self.assertEqual(op, 8)
        self.assertEqual(struct.unpack("!H", data[:2])[0], 1008)
        for c in cs:
            c.close()
        time.sleep(0.2)
        again = Client(self.port, xff="192.0.2.50")       # slots are freed on disconnect
        again.send_json({"op": "host", "v": 1})
        self.assertEqual(again.recv_json()["op"], "room")
        again.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
