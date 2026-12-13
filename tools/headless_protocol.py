#!/usr/bin/env python3
"""Strict reference codec for the disposable headless-client control bridge.

This is not a network protocol and is not wired to a game client yet. It defines
an ASCII-safe, delimiter-preserving framing contract for a future local IPC
adapter. Each frame is one complete string in the shared queue.
"""
from __future__ import annotations

import re
from urllib.parse import quote_from_bytes, unquote_to_bytes

VERSION = "IRP1"
MAX_FRAME_BYTES = 16_384
MAX_FIELD_BYTES = 4_096
MAX_ARGUMENTS = 64
_TOKEN = re.compile(r"^[A-Za-z][A-Za-z0-9_.-]{0,63}$")
_REQUEST_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
_ENCODED_FIELD = re.compile(r"^(?:[A-Za-z0-9._~-]|%[0-9A-Fa-f]{2})*$")
_BAD_ESCAPE = re.compile(r"%(?![0-9A-Fa-f]{2})")


class ProtocolError(ValueError):
    """Raised when a control frame is malformed or exceeds its limits."""


def _check_token(value: str, label: str) -> None:
    if not isinstance(value, str) or not _TOKEN.fullmatch(value):
        raise ProtocolError(f"invalid {label}")


def _check_request_id(value: str) -> None:
    if not isinstance(value, str) or not _REQUEST_ID.fullmatch(value):
        raise ProtocolError("invalid request id")


def _encode_field(value: str) -> str:
    if not isinstance(value, str):
        raise ProtocolError("field must be text")
    raw = value.encode("utf-8", errors="strict")
    if b"\\x00" in raw:
        raise ProtocolError("NUL bytes are not supported")
    if len(raw) > MAX_FIELD_BYTES:
        raise ProtocolError("field exceeds byte limit")
    return quote_from_bytes(raw, safe="-._~")


def _decode_field(value: str) -> str:
    if not _ENCODED_FIELD.fullmatch(value) or _BAD_ESCAPE.search(value):
        raise ProtocolError("field is not valid percent-encoded ASCII")
    try:
        raw = unquote_to_bytes(value)
        if b"\\x00" in raw:
            raise ProtocolError("NUL bytes are not supported")
        if len(raw) > MAX_FIELD_BYTES:
            raise ProtocolError("field exceeds byte limit")
        return raw.decode("utf-8", errors="strict")
    except UnicodeDecodeError as exc:
        raise ProtocolError("field is not valid UTF-8") from exc


def _finish(parts: list[str]) -> str:
    frame = "|".join(parts)
    if len(frame.encode("ascii")) > MAX_FRAME_BYTES:
        raise ProtocolError("frame exceeds byte limit")
    return frame


def _split(frame: str, expected_kind: str) -> list[str]:
    if not isinstance(frame, str):
        raise ProtocolError("frame must be text")
    try:
        raw = frame.encode("ascii", errors="strict")
    except UnicodeEncodeError as exc:
        raise ProtocolError("frame must contain ASCII only") from exc
    if len(raw) > MAX_FRAME_BYTES:
        raise ProtocolError("frame exceeds byte limit")
    parts = frame.split("|")
    if len(parts) < 5 or parts[0] != VERSION or parts[1] != expected_kind:
        raise ProtocolError("invalid frame header")
    _check_request_id(parts[2])
    return parts


def _parse_count(value: str) -> int:
    if not value.isascii() or not value.isdecimal():
        raise ProtocolError("invalid field count")
    count = int(value)
    if count > MAX_ARGUMENTS or str(count) != value:
        raise ProtocolError("field count out of range or non-canonical")
    return count


def encode_request(request_id: str, command: str, arguments: tuple[str, ...] | list[str]) -> str:
    _check_request_id(request_id)
    _check_token(command, "command")
    if not isinstance(arguments, (tuple, list)) or len(arguments) > MAX_ARGUMENTS:
        raise ProtocolError("invalid argument list")
    return _finish([VERSION, "REQ", request_id, command, str(len(arguments)),
                    *(_encode_field(item) for item in arguments)])


def decode_request(frame: str) -> tuple[str, str, list[str]]:
    parts = _split(frame, "REQ")
    _check_token(parts[3], "command")
    count = _parse_count(parts[4])
    if len(parts) != 5 + count:
        raise ProtocolError("argument count does not match frame")
    return parts[2], parts[3], [_decode_field(item) for item in parts[5:]]


def encode_response(request_id: str, status: str, fields: tuple[str, ...] | list[str] = ()) -> str:
    _check_request_id(request_id)
    _check_token(status, "status")
    if not isinstance(fields, (tuple, list)) or len(fields) > MAX_ARGUMENTS:
        raise ProtocolError("invalid response field list")
    return _finish([VERSION, "RES", request_id, status, str(len(fields)),
                    *(_encode_field(item) for item in fields)])


def decode_response(frame: str) -> tuple[str, str, list[str]]:
    parts = _split(frame, "RES")
    _check_token(parts[3], "status")
    count = _parse_count(parts[4])
    if len(parts) != 5 + count:
        raise ProtocolError("response field count does not match frame")
    return parts[2], parts[3], [_decode_field(item) for item in parts[5:]]


if __name__ == "__main__":
    import argparse
    import json
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--request-id", default="smoke-1")
    parser.add_argument("--command", default="dialog")
    parser.add_argument("--argument", action="append", default=[])
    args = parser.parse_args()
    print(encode_request(args.request_id, args.command, args.argument))
