import tempfile
import threading
import time
import unittest
from pathlib import Path

from tools.headless_protocol import decode_request, encode_response
from tools.headless_remote_transport import FileQueueTransport, RemoteBridgeError


class FileQueueTransportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.directory = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_round_trip_preserves_pipe_empty_and_unicode_fields(self):
        transport = FileQueueTransport(self.directory, timeout=1, poll_interval=0.005)
        received = {}

        def peer():
            deadline = time.monotonic() + 0.5
            while time.monotonic() < deadline:
                queue = self.directory / "rcq"
                if queue.exists():
                    request = queue.read_text(encoding="ascii")
                    request_id, command, args = decode_request(request)
                    received.update(request_id=request_id, command=command, args=args)
                    (self.directory / "rcr").write_text(
                        encode_response(request_id, "ok", ["accepted", ""]),
                        encoding="ascii",
                    )
                    return
                time.sleep(0.005)

        worker = threading.Thread(target=peer)
        worker.start()
        result = transport.command("dialog", ["17", "1", "0", "left|right", "", "Bandung 雪"])
        worker.join()
        self.assertEqual(result, ["accepted", ""])
        self.assertEqual(received["command"], "dialog")
        self.assertEqual(received["args"], ["17", "1", "0", "left|right", "", "Bandung 雪"])
        self.assertTrue(received["request_id"])

    def test_rejects_bridge_error_response(self):
        transport = FileQueueTransport(self.directory, timeout=1, poll_interval=0.005)

        def peer():
            deadline = time.monotonic() + 0.5
            while time.monotonic() < deadline:
                queue = self.directory / "rcq"
                if queue.exists():
                    request_id, _, _ = decode_request(queue.read_text(encoding="ascii"))
                    (self.directory / "rcr").write_text(
                        encode_response(request_id, "err", ["unsupported command"]),
                        encoding="ascii",
                    )
                    return
                time.sleep(0.005)

        worker = threading.Thread(target=peer)
        worker.start()
        with self.assertRaisesRegex(RemoteBridgeError, "unsupported command"):
            transport.command("not_supported")
        worker.join()

    def test_ignores_uncorrelated_stale_response(self):
        transport = FileQueueTransport(self.directory, timeout=1, poll_interval=0.005)
        (self.directory / "rcr").write_text(
            encode_response("old-request", "ok", ["stale"]), encoding="ascii"
        )

        def peer():
            deadline = time.monotonic() + 0.5
            while time.monotonic() < deadline:
                queue = self.directory / "rcq"
                if queue.exists():
                    request_id, _, _ = decode_request(queue.read_text(encoding="ascii"))
                    (self.directory / "rcr").write_text(
                        encode_response("stale-request", "ok", ["stale"]), encoding="ascii"
                    )
                    time.sleep(0.02)
                    (self.directory / "rcr").write_text(
                        encode_response(request_id, "ok", ["fresh"]), encoding="ascii"
                    )
                    return
                time.sleep(0.005)

        worker = threading.Thread(target=peer)
        worker.start()
        self.assertEqual(transport.command("ping"), ["fresh"])
        worker.join()

    def test_timeout_cleans_its_own_request(self):
        transport = FileQueueTransport(self.directory, timeout=0.04, poll_interval=0.005)
        with self.assertRaisesRegex(RemoteBridgeError, "no correlated response"):
            transport.command("ping")
        self.assertFalse((self.directory / "rcq").exists())


if __name__ == "__main__":
    unittest.main()
