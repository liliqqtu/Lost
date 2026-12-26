"""Shared types for the offline Lost content validator."""
from __future__ import annotations

from dataclasses import dataclass

KINDS = ("characters", "classes", "skills", "maps", "chapters", "events", "dialogues")
SCHEMA_NAMES = {
    "characters": "character",
    "classes": "class",
    "skills": "skill",
    "maps": "map",
    "chapters": "chapter",
    "events": "event",
    "dialogues": "dialogue",
}


@dataclass(frozen=True, order=True)
class Issue:
    """One actionable diagnostic. path is an RFC 6901 JSON Pointer (root: '')."""
    file: str
    path: str
    code: str
    message: str


def pointer(parts) -> str:
    return "".join("/" + str(part).replace("~", "~0").replace("/", "~1") for part in parts)


class Registry(dict):
    """Typed content records; files[kind][id] retains source paths."""
    def __init__(self):
        super().__init__((kind, {}) for kind in KINDS)
        self.files: dict[str, dict[str, str]] = {kind: {} for kind in KINDS}
