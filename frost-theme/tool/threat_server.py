#!/usr/bin/env python3
"""Server SEC-OPS: log UFW -> WebSocket, dengan token, TLS, riwayat SQLite,
dan pemblokiran otomatis (opsional).

pip install 'websockets>=13' geoip2
export SECOPS_TOKEN=$(openssl rand -hex 24)
python3 threat_server.py --log /var/log/ufw.log --db GeoLite2-City.mmdb \
    --lat -6.2 --lng 106.8 --cert fullchain.pem --key privkey.pem
Aplikasi: ketik di konsol SEC-OPS `server wss://nama-host:8765/?token=TOKEN`
(atau saat build: --dart-define=FORGE_WS_URL=...)
Sertifikat harus dipercaya HP (self-signed akan ditolak).
Catatan: token ikut tertanam di APK, jadi jangan bagikan APK itu.
"""
import argparse, asyncio, collections, hmac, ipaddress, json, os, re, sqlite3, ssl, subprocess, time
from urllib.parse import parse_qs, urlsplit

FIELD = re.compile(r"\b(SRC|DPT)=(\S+)")
NAMES = {"US": "USA", "ID": "Indonesia", "SG": "Singapura", "IN": "India", "AU": "Australia"}
PORTS = {22: "SSH", 23: "Telnet", 80: "HTTP", 443: "HTTPS", 445: "SMB", 3389: "RDP"}


def parse_line(line):
    """(ip, port) dari baris blokir UFW, atau None."""
    if "[UFW BLOCK]" not in line:
        return None
    f = dict(FIELD.findall(line))
    try:
        ip = str(ipaddress.ip_address(f["SRC"]))
    except (KeyError, ValueError):
        return None
    port = f.get("DPT", "")
    return ip, int(port) if port.isdigit() else 0


def authorized(path, token):
    if not token:
        return True
    got = parse_qs(urlsplit(path).query).get("token", [""])[0]
    return hmac.compare_digest(got.encode(), token.encode())


class Store:
    def __init__(self, path):
        self.db = sqlite3.connect(path)
        self.db.execute("CREATE TABLE IF NOT EXISTS ev(ts REAL, ip TEXT, iso TEXT,"
                        " country TEXT, lat REAL, lng REAL, port INTEGER)")
        self.db.execute("CREATE INDEX IF NOT EXISTS ev_ts ON ev(ts)")
        self.db.execute("CREATE TABLE IF NOT EXISTS blocked(ip TEXT PRIMARY KEY, ts REAL)")

    def add(self, *row):
        with self.db:
            self.db.execute("INSERT INTO ev VALUES(?,?,?,?,?,?,?)", row)

    def purge(self, days):
        with self.db:
            self.db.execute("DELETE FROM ev WHERE ts < ?", (time.time() - days * 86400,))

    def one(self, sql, *a):
        return self.db.execute(sql, a).fetchone()[0]

    def snapshot(self, lat, lng):
        now = time.time()
        q = self.db.execute
        day = now - 86400
        out = {
            "stats": {
                "attacks": self.one("SELECT COUNT(*) FROM ev"),
                "blocked": self.one("SELECT COUNT(*) FROM ev"),
                "perMin": self.one("SELECT COUNT(*) FROM ev WHERE ts > ?", now - 60),
                "activeIps": self.one("SELECT COUNT(DISTINCT ip) FROM ev WHERE ts > ?", now - 60),
            },
            # Satu titik per lokasi asal (24 jam); asal Indonesia selalu ikut lebih dulu.
            "flows": [[a, b, lat, lng] for a, b in q(
                "SELECT lat, lng FROM ev WHERE ts > ? GROUP BY lat, lng"
                " ORDER BY MAX(iso = 'ID') DESC, MAX(ts) DESC LIMIT 40", (day,))],
            "logs": [{"id": 10**9 + i, "time": time.strftime("%H:%M:%S", time.localtime(t)),
                      "level": "blokir", "msg": f"Diblokir {ip} ({c}) port {p}"}
                     for i, t, ip, c, p in q(
                         "SELECT rowid, ts, ip, country, port FROM ev ORDER BY ts DESC LIMIT 8")],
        }
        rows = q("SELECT iso, country, COUNT(*) n FROM ev WHERE ts > ? GROUP BY iso"
                 " ORDER BY n DESC LIMIT 5", (day,)).fetchall()
        if rows:  # daftar kosong akan menimpa data aplikasi, jadi tidak dikirim
            out["countries"] = [{"name": NAMES.get(i, c), "val": round(100 * n / rows[0][2])}
                                for i, c, n in rows]
        rows = q("SELECT port, COUNT(*) n FROM ev WHERE ts > ? GROUP BY port"
                 " ORDER BY n DESC LIMIT 5", (day,)).fetchall()
        if rows:
            total = self.one("SELECT COUNT(*) FROM ev WHERE ts > ?", day)
            out["threats"] = [{"name": f"Port {p} {PORTS.get(p, '')}".strip(),
                               "val": round(100 * n / total)} for p, n in rows]
        return out


def maybe_block(store, ip, threshold, allow, run=subprocess.run):
    """Blokir IP publik yang melewati ambang dalam 10 menit. True bila diblokir."""
    addr = ipaddress.ip_address(ip)
    if not threshold or not addr.is_global or any(addr in n for n in allow):
        return False
    if store.one("SELECT COUNT(*) FROM blocked WHERE ip = ?", ip):
        return False
    hits = store.one("SELECT COUNT(*) FROM ev WHERE ip = ? AND ts > ?", ip, time.time() - 600)
    if hits < threshold:
        return False
    if run(["ufw", "prepend", "deny", "from", ip]).returncode != 0:
        return False
    with store.db:
        store.db.execute("INSERT INTO blocked VALUES(?,?)", (ip, time.time()))
    return True


async def tail(args, store, allow):
    import geoip2.database, geoip2.errors
    geo = geoip2.database.Reader(args.db)
    f = open(args.log, errors="replace")
    f.seek(0, 2)
    while True:
        line = f.readline()
        if not line:
            await asyncio.sleep(0.5)
            st = os.stat(args.log)  # log dirotasi: buka ulang
            if st.st_ino != os.fstat(f.fileno()).st_ino or st.st_size < f.tell():
                f.close()
                f = open(args.log, errors="replace")
            continue
        hit = parse_line(line)
        if not hit:
            continue
        ip, port = hit
        try:
            c = geo.city(ip)
        except (geoip2.errors.AddressNotFoundError, ValueError):
            continue
        if c.location.latitude is None:
            continue
        store.add(time.time(), ip, c.country.iso_code or "", c.country.name or "?",
                  c.location.latitude, c.location.longitude, port)
        maybe_block(store, ip, args.autoblock, allow)


async def main(args):
    from websockets.asyncio.server import broadcast, serve
    token = os.environ.get("SECOPS_TOKEN", "")
    local = args.host in ("127.0.0.1", "::1", "localhost")
    if not local and not args.insecure and not (token and args.cert and args.key):
        raise SystemExit("Butuh SECOPS_TOKEN, --cert, dan --key (atau --insecure).")
    tls = None
    if args.cert:
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(args.cert, args.key)
    store = Store(args.history)
    allow = [ipaddress.ip_network(n, strict=False) for n in args.allow]

    def gate(conn, request):
        if not authorized(request.path, token):
            return conn.respond(401, "token salah\n")

    async def handle(ws):
        await ws.send(json.dumps(store.snapshot(args.lat, args.lng)))
        await ws.wait_closed()

    async with serve(handle, args.host, args.port, ssl=tls, process_request=gate) as server:
        task = asyncio.create_task(tail(args, store, allow))
        while True:
            await asyncio.sleep(2)
            if task.done():
                task.result()
            store.purge(args.keep_days)
            broadcast(server.connections, json.dumps(store.snapshot(args.lat, args.lng)))


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--log", required=True)
    p.add_argument("--db", required=True, help="GeoLite2-City.mmdb")
    p.add_argument("--lat", type=float, required=True)
    p.add_argument("--lng", type=float, required=True)
    p.add_argument("--host", default="0.0.0.0")
    p.add_argument("--port", type=int, default=8765)
    p.add_argument("--cert")
    p.add_argument("--key")
    p.add_argument("--insecure", action="store_true")
    p.add_argument("--history", default="secops.db")
    p.add_argument("--keep-days", type=int, default=30)
    p.add_argument("--autoblock", type=int, default=0, help="ambang hit/10 menit; 0 = mati")
    p.add_argument("--allow", action="append", default=[], help="IP/CIDR yang tak boleh diblokir")
    asyncio.run(main(p.parse_args()))
