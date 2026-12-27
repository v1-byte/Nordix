import ipaddress, os, tempfile, time, unittest
from types import SimpleNamespace

import threat_server as s

LINE = "x kernel: [UFW BLOCK] IN=eth0 SRC=8.8.8.8 DST=10.0.0.2 PROTO=TCP SPT=5 DPT=22"
ok = lambda cmd: SimpleNamespace(returncode=0)


class T(unittest.TestCase):
    def test_parse(self):
        self.assertEqual(s.parse_line(LINE), ("8.8.8.8", 22))
        self.assertIsNone(s.parse_line(LINE.replace("BLOCK", "ALLOW")))
        self.assertIsNone(s.parse_line(LINE.replace("8.8.8.8", "bukan-ip")))

    def test_token(self):
        self.assertTrue(s.authorized("/?token=abc", "abc"))
        self.assertFalse(s.authorized("/?token=salah", "abc"))
        self.assertFalse(s.authorized("/", "abc"))

    def test_history_and_block(self):
        path = os.path.join(tempfile.mkdtemp(), "h.db")
        st = s.Store(path)
        self.assertNotIn("countries", st.snapshot(0, 0))
        for _ in range(3):
            st.add(time.time(), "8.8.8.8", "US", "United States", 1.0, 2.0, 22)
        snap = s.Store(path).snapshot(-6.2, 106.8)  # dibuka ulang
        self.assertEqual(snap["stats"]["attacks"], 3)
        self.assertEqual(snap["countries"], [{"name": "USA", "val": 100}])
        self.assertEqual(snap["threats"], [{"name": "Port 22 SSH", "val": 100}])
        self.assertEqual(snap["flows"][0], [1.0, 2.0, -6.2, 106.8])
        allow = [ipaddress.ip_network("8.8.8.0/24")]
        self.assertFalse(s.maybe_block(st, "8.8.8.8", 3, allow, ok))
        self.assertFalse(s.maybe_block(st, "192.168.1.2", 1, [], ok))
        self.assertFalse(s.maybe_block(st, "8.8.8.8", 0, [], ok))
        self.assertTrue(s.maybe_block(st, "8.8.8.8", 3, [], ok))
        self.assertFalse(s.maybe_block(st, "8.8.8.8", 3, [], ok))
        st.purge(-1)
        self.assertEqual(st.snapshot(0, 0)["stats"]["attacks"], 0)

    def test_flows_indonesia_dulu(self):
        st = s.Store(os.path.join(tempfile.mkdtemp(), "f.db"))
        now = time.time()
        st.add(now - 50, "1.1.1.1", "ID", "Indonesia", -6.9, 107.6, 22)
        for _ in range(3):
            st.add(now, "8.8.8.8", "US", "United States", 1.0, 2.0, 22)
        self.assertEqual(st.snapshot(-6.2, 106.8)["flows"],
                         [[-6.9, 107.6, -6.2, 106.8], [1.0, 2.0, -6.2, 106.8]])


if __name__ == "__main__":
    unittest.main()
