"""Explicit module registry. All external integrations start disabled."""
from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class ModuleStatus:
    name: str
    enabled: bool
    mode: str


MODULES = (
    "community",
    "staff_assistant",
    "player_support",
    "github_assistant",
    "server_monitor",
    "anticheat_observer",
    "economy_observer",
    "events",
    "npc_dialogue",
)


def module_status() -> tuple[ModuleStatus, ...]:
    return tuple(ModuleStatus(name=name, enabled=False, mode="disabled") for name in MODULES)
