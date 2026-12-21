import json
import unittest
from urllib.request import urlopen
from urllib.error import HTTPError
from http.server import ThreadingHTTPServer
from threading import Thread

from botapp.config import load_settings
from botapp.modules import MODULES, module_status
from botapp.server import Handler


class ConfigTests(unittest.TestCase):
    def test_defaults_are_loopback_and_integrations_disabled(self):
        settings = load_settings({})
        self.assertEqual(settings.host, "127.0.0.1")
        self.assertFalse(settings.enable_modules)

    def test_public_bind_is_rejected(self):
        with self.assertRaises(ValueError):
            load_settings({"BOT_HOST": "0.0.0.0"})

    def test_invalid_port_is_rejected(self):
        with self.assertRaises(ValueError):
            load_settings({"BOT_PORT": "80"})


class ModuleTests(unittest.TestCase):
    def test_all_modules_are_registered_but_disabled(self):
        states = module_status()
        self.assertEqual(tuple(s.name for s in states), MODULES)
        self.assertTrue(all(not s.enabled for s in states))


class HealthEndpointTests(unittest.TestCase):
    def test_health_returns_only_status_and_disabled_modules(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with urlopen(f"http://127.0.0.1:{server.server_port}/health", timeout=2) as response:
                payload = json.loads(response.read())
                self.assertEqual(response.status, 200)
                self.assertFalse(payload["integrations_enabled"])
                self.assertEqual(len(payload["modules"]), len(MODULES))
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=2)

    def test_unknown_route_is_not_found(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with self.assertRaises(HTTPError) as caught:
                urlopen(f"http://127.0.0.1:{server.server_port}/admin", timeout=2)
            self.assertEqual(caught.exception.code, 404)
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=2)


if __name__ == "__main__":
    unittest.main()
