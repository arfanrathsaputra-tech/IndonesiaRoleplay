"""Regression model for the legacy pipe parser inspected in mcponmysamp.

This mirrors Lua string.gmatch(raw, "[^|]+"): empty fields disappear and
literal delimiters split a value. It is intentionally a model, not upstream
code and not a live RakClient integration test.
"""
import unittest

from tools.headless_protocol import decode_request, encode_request


def legacy_lua_fields(raw: str) -> list[str]:
    # Lua pattern [^|]+ yields only non-empty runs between pipe characters.
    return [part for part in raw.split("|") if part != ""]


class LegacyBridgeAuditTests(unittest.TestCase):
    def test_trailing_empty_dialog_input_is_dropped_by_legacy_framing(self):
        fields = legacy_lua_fields("pid-1|dialog|7|0|-1|")
        self.assertEqual(fields, ["pid-1", "dialog", "7", "0", "-1"])
        self.assertNotEqual(len(fields[2:]), 4)

    def test_empty_middle_argument_shifts_legacy_dialog_fields(self):
        fields = legacy_lua_fields("pid-2|dialog|7|1||password")
        self.assertEqual(fields, ["pid-2", "dialog", "7", "1", "password"])
        self.assertNotEqual(fields[2:], ["7", "1", "", "password"])

    def test_pipe_in_dialog_input_is_split_by_legacy_framing(self):
        fields = legacy_lua_fields("pid-3|dialog|7|1|0|left|right")
        self.assertEqual(fields[2:], ["7", "1", "0", "left", "right"])

    def test_irp1_reference_codec_preserves_empty_pipe_and_unicode(self):
        arguments = ["7", "1", "0", "Bandung | Indonesia — 雪", ""]
        frame = encode_request("audit-1", "dialog", arguments)
        self.assertEqual(
            decode_request(frame),
            ("audit-1", "dialog", arguments),
        )


if __name__ == "__main__":
    unittest.main()
