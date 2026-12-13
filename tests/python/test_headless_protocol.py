import unittest

from tools.headless_protocol import (
    MAX_ARGUMENTS,
    MAX_FIELD_BYTES,
    MAX_FRAME_BYTES,
    ProtocolError,
    decode_request,
    decode_response,
    encode_request,
    encode_response,
)


class HeadlessProtocolTests(unittest.TestCase):
    def test_round_trip_preserves_delimiters_empty_and_unicode(self):
        values = ["", "left|right", "100%", "baris\nsatu\r\ndua", "Bandung — Indonesia", "雪"]
        frame = encode_request("req_001", "dialog", values)
        self.assertTrue(frame.isascii())
        self.assertEqual(decode_request(frame), ("req_001", "dialog", values))

    def test_golden_request_frame_matches_lua_reference(self):
        expected = "IRP1|REQ|req_1|dialog|3|a%7Cb||100%25"
        self.assertEqual(encode_request("req_1", "dialog", ["a|b", "", "100%"]), expected)
        self.assertEqual(decode_request(expected), ("req_1", "dialog", ["a|b", "", "100%"]))

    def test_round_trip_response_preserves_empty_fields(self):
        values = ["", "DIALOG_PROBE_RESPONSE_RECEIVED", "input-length=0"]
        frame = encode_response("req-2", "ok", values)
        self.assertEqual(decode_response(frame), ("req-2", "ok", values))

    def test_zero_argument_request(self):
        self.assertEqual(decode_request(encode_request("x", "ping", [])), ("x", "ping", []))

    def test_rejects_raw_delimiter_in_encoded_field(self):
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|1|a|b")

    def test_rejects_wrong_argument_count(self):
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|2|only-one")

    def test_rejects_invalid_percent_escape(self):
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|1|bad%2")

    def test_rejects_invalid_utf8(self):
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|1|%FF")

    def test_rejects_noncanonical_count(self):
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|01|")

    def test_rejects_nul_bytes(self):
        with self.assertRaises(ProtocolError):
            encode_request("x", "dialog", ["before\x00after"])
        with self.assertRaises(ProtocolError):
            decode_request("IRP1|REQ|x|dialog|1|before%00after")

    def test_rejects_oversized_frame(self):
        wide_utf8 = "é" * (MAX_FIELD_BYTES // 2)
        with self.assertRaises(ProtocolError):
            encode_request("x", "dialog", [wide_utf8, wide_utf8])

    def test_rejects_oversized_field(self):
        with self.assertRaises(ProtocolError):
            encode_request("x", "dialog", ["a" * (MAX_FIELD_BYTES + 1)])

    def test_rejects_too_many_arguments(self):
        with self.assertRaises(ProtocolError):
            encode_request("x", "dialog", [""] * (MAX_ARGUMENTS + 1))

    def test_rejects_invalid_header_and_tokens(self):
        for frame in ("IRP2|REQ|x|dialog|0", "IRP1|RES|x|dialog|0", "IRP1|REQ|bad id|dialog|0"):
            with self.subTest(frame=frame), self.assertRaises(ProtocolError):
                decode_request(frame)
        with self.assertRaises(ProtocolError):
            encode_request("x", "dialog|extra", [])

    def test_rejects_truncated_and_trailing_data(self):
        for frame in ("IRP1|REQ|x|dialog", "IRP1|REQ|x|dialog|0|unexpected"):
            with self.subTest(frame=frame), self.assertRaises(ProtocolError):
                decode_request(frame)


if __name__ == "__main__":
    unittest.main()
