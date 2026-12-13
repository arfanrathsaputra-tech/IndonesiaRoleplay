#!/usr/bin/env python3
"""Single-flight file transport for the IRP1 headless-client control bridge.

This is a local IPC adapter only. It does not connect to a game server or
implement RakNet/RPC. The matching Lua peer must use the IRP1 codec too.
"""
from __future__ import annotations

import os
import tempfile
import threading
import time
from pathlib import Path
from typing import Sequence

from tools.headless_protocol import (
    ProtocolError,
    decode_response,
    encode_request,
)


class RemoteBridgeError(RuntimeError):
    """The local Lua bridge returned an error or failed to respond."""


class FileQueueTransport:
    """Exchange one correlated IRP1 request/response through shared files.

    The upstream Candidate A bridge has one request file and one response
    file, so this class intentionally serializes requests per instance.
    Multiple instances must not share the same directory concurrently.
    """

    QUEUE_KEY = "rcq"
    RESPONSE_KEY = "rcr"

    def __init__(
        self,
        shared_dir: str | os.PathLike[str] | None = None,
        *,
        timeout: float = 5.0,
        poll_interval: float = 0.02,
    ) -> None:
        if timeout <= 0 or poll_interval <= 0:
            raise ValueError("timeout and poll_interval must be positive")
        self.directory = Path(
            shared_dir
            or os.environ.get("RAKCLIENT_SHARED_DIR")
            or Path(tempfile.gettempdir()) / "rakclient-shared"
        )
        self.timeout = timeout
        self.poll_interval = poll_interval
        self._lock = threading.Lock()
        self._sequence = 0

    @property
    def queue_path(self) -> Path:
        return self.directory / self.QUEUE_KEY

    @property
    def response_path(self) -> Path:
        return self.directory / self.RESPONSE_KEY

    def _write_atomic(self, path: Path, value: str) -> None:
        self.directory.mkdir(parents=True, exist_ok=True)
        temporary = path.with_name(path.name + f".tmp.{os.getpid()}.{threading.get_ident()}")
        try:
            temporary.write_text(value, encoding="ascii", newline="")
            os.replace(temporary, path)
        finally:
            try:
                temporary.unlink()
            except FileNotFoundError:
                pass

    @staticmethod
    def _unlink_if_unchanged(path: Path, expected: str) -> None:
        try:
            if path.read_text(encoding="ascii") == expected:
                path.unlink()
        except FileNotFoundError:
            pass

    def command(
        self,
        command: str,
        arguments: Sequence[str] = (),
        *,
        timeout: float | None = None,
    ) -> list[str]:
        wait_seconds = self.timeout if timeout is None else timeout
        if wait_seconds <= 0:
            raise ValueError("timeout must be positive")

        with self._lock:
            self._sequence += 1
            request_id = f"{os.getpid()}-{self._sequence}"
            frame = encode_request(request_id, command, list(arguments))

            self.directory.mkdir(parents=True, exist_ok=True)
            try:
                self.response_path.unlink()
            except FileNotFoundError:
                pass
            self._write_atomic(self.queue_path, frame)

            deadline = time.monotonic() + wait_seconds
            while time.monotonic() < deadline:
                try:
                    response = self.response_path.read_text(encoding="ascii")
                except FileNotFoundError:
                    time.sleep(self.poll_interval)
                    continue

                try:
                    response_id, status, fields = decode_response(response)
                except ProtocolError as exc:
                    raise RemoteBridgeError("malformed IRP1 response from local bridge") from exc

                if response_id != request_id:
                    time.sleep(self.poll_interval)
                    continue

                self._unlink_if_unchanged(self.response_path, response)
                self._unlink_if_unchanged(self.queue_path, frame)
                if status != "ok":
                    detail = fields[0] if fields else "unspecified bridge error"
                    raise RemoteBridgeError(detail)
                return fields

            self._unlink_if_unchanged(self.queue_path, frame)
            raise RemoteBridgeError(f"no correlated response for command {command!r}")

