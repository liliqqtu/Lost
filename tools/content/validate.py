#!/usr/bin/env python3
"""Read-only structural and semantic validation of one Lost content pack.

JSON files are declarations, not executable Godot resources. This command does
not import assets, create files, run scripts, or mutate the input dictionaries.
"""
from __future__ import annotations

import argparse
import importlib
import json
from pathlib import Path, PurePosixPath
import re
import sys

if __package__:
    from .registry import Issue, KINDS, Registry, SCHEMA_NAMES, pointer
else:
    from registry import Issue, KINDS, Registry, SCHEMA_NAMES, pointer

MAX_JSON_BYTES = 1024 * 1024
MAX_CONTENT_FILES = 2048
MAX_TOTAL_JSON_BYTES = 32 * 1024 * 1024
MAX_JSON_DEPTH = 64
MAX_JSON_NODES = 50000
MAX_CONTAINER_ITEMS = 2048
MAX_SCHEMA_ERRORS_PER_FILE = 50
MAX_DIAGNOSTICS = 500
MAX_DIAGNOSTIC_LENGTH = 500
# Portable for every authored ID, even references/state that never become a
# filename: persistence and native runtime must accept exactly the same set.
# This pattern is also present in all eight standalone JSON Schemas.
ID_RE = re.compile(r"^(?!(?:con|prn|aux|nul|com[1-9]|lpt[1-9])$)[a-z][a-z0-9_]{0,63}$(?![\s\S])", re.ASCII)
RESOURCE_RULES = {
    "items": ((("data", "items"),), ".tres"),
    "tilesets": ((("data", "Tilesets"), ("data", "terrain")), ".tres"),
    "icons": ((("assets", "graphics", "skill"),), ".png"),
}


class InputError(ValueError):
    """Path or data error safe to report to an author."""


def _reject_duplicate_keys(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise InputError(f"duplicate JSON member {key!r}")
        obj[key] = value
    return obj


def _reject_nonfinite(token):
    raise InputError(f"non-finite number {token!r} is not valid JSON")


def _check_tree(value, depth=0, count=None):
    if count is None:
        count = [0]
    count[0] += 1
    if count[0] > MAX_JSON_NODES:
        raise InputError(f"JSON exceeds {MAX_JSON_NODES} values")
    # Python accepts overflowing finite literals as infinity (e.g. 1e999).
    if depth > MAX_JSON_DEPTH:
        raise InputError(f"JSON nesting exceeds {MAX_JSON_DEPTH}")
    if isinstance(value, float) and not (-float("inf") < value < float("inf")):
        raise InputError("non-finite number is not valid JSON")
    if isinstance(value, (dict, list)) and len(value) > MAX_CONTAINER_ITEMS:
        raise InputError(f"JSON container exceeds {MAX_CONTAINER_ITEMS} members")
    if isinstance(value, dict):
        for key, child in value.items():
            _check_tree(key, depth + 1, count)
            _check_tree(child, depth + 1, count)
    elif isinstance(value, list):
        for child in value:
            _check_tree(child, depth + 1, count)
    elif isinstance(value, str):
        # A lone escaped surrogate cannot be written back as valid UTF-8.
        if any(0xD800 <= ord(char) <= 0xDFFF for char in value):
            raise InputError("unpaired Unicode surrogate is not valid UTF-8")


def _read_json(path: Path):
    if not path.is_file():
        raise InputError("expected a regular file")
    try:
        with path.open("rb") as file:
            raw = file.read(MAX_JSON_BYTES + 1)
        if len(raw) > MAX_JSON_BYTES:
            raise InputError(f"file exceeds {MAX_JSON_BYTES} bytes")
        obj = json.loads(
            raw.decode("utf-8"), object_pairs_hook=_reject_duplicate_keys,
            parse_constant=_reject_nonfinite,
        )
        _check_tree(obj)
        return obj
    except (OSError, UnicodeError, ValueError, RecursionError) as exc:
        raise InputError(str(exc)) from exc


def _path_parts(relative: str) -> tuple[str, ...]:
    # Do not use PurePosixPath to silently normalize "." or empty segments.
    if not isinstance(relative, str) or not relative or len(relative) > 300:
        raise InputError("expected a non-empty relative POSIX path")
    if "\\" in relative or ":" in relative or any(ord(c) < 32 or ord(c) == 127 for c in relative):
        raise InputError("backslashes, drive/URI prefixes and control characters are forbidden")
    parts = tuple(relative.split("/"))
    if any(part in ("", ".", "..") or part.endswith((" ", ".")) for part in parts):
        raise InputError("absolute paths, empty/dot/dot-dot segments and trailing spaces/dots are forbidden")
    # Windows-reserved names are invalid for portable source packs.
    if any(re.fullmatch(r"(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])", part.split(".")[0]) for part in parts):
        raise InputError("Windows-reserved device names are forbidden")
    if any(any(c in part for c in '<>"|?*') for part in parts):
        raise InputError("Windows-reserved characters are forbidden")
    return parts


def _safe_file(base: Path, relative: str, *, suffix: str, prefix=()) -> Path:
    parts = _path_parts(relative)
    if len(parts) <= len(prefix) or parts[:len(prefix)] != prefix:
        raise InputError(f"path must be under {'/'.join(prefix) or '.'}/")
    if PurePosixPath(relative).suffix != suffix:
        raise InputError(f"expected a {suffix} file")
    current = base
    try:
        if base.is_symlink() or not base.is_dir():
            raise InputError("base must be a real directory")
        for part in parts:
            # Explicit name comparison catches case mismatches on Windows.
            if not current.is_dir() or part not in {entry.name for entry in current.iterdir()}:
                raise InputError("file does not exist with this exact path/case")
            current = current / part
            if current.is_symlink():
                raise InputError("symbolic links are forbidden")
            # Windows reparse points (including directory junctions) may not
            # be reported as symlinks. Refuse them as an extra boundary check.
            if getattr(current.lstat(), "st_file_attributes", 0) & 0x400:
                raise InputError("filesystem reparse points are forbidden")
        if not current.resolve().is_relative_to(base.resolve()):
            raise InputError("path escapes its base directory")
        if not current.is_file():
            raise InputError("expected a regular file")
    except OSError as exc:
        raise InputError(str(exc)) from exc
    return current


def _get_validator(repo_root: Path, schema_name: str):
    # Only trusted, repository-local schemas are ever loaded. Author data is
    # not accepted as a schema, and refs may only address local fragments.
    from jsonschema import Draft202012Validator, validators
    schema_path = _safe_file(repo_root, f"schemas/{schema_name}.schema.json", suffix=".json", prefix=("schemas",))
    schema = _read_json(schema_path)

    def check_refs(value):
        if isinstance(value, dict):
            for name, child in value.items():
                if name in ("$ref", "$dynamicRef", "$recursiveRef") and (
                    not isinstance(child, str) or not child.startswith("#")
                ):
                    raise InputError("schema references must stay within the same schema")
                check_refs(child)
        elif isinstance(value, list):
            for child in value:
                check_refs(child)

    check_refs(schema)
    Draft202012Validator.check_schema(schema)
    strict_types = Draft202012Validator.TYPE_CHECKER.redefine("integer", lambda checker, value: type(value) is int)
    strict_validator = validators.extend(Draft202012Validator, type_checker=strict_types)
    return strict_validator(schema)


def _bounded_message(message: str) -> str:
    return message if len(message) <= MAX_DIAGNOSTIC_LENGTH else message[:MAX_DIAGNOSTIC_LENGTH] + "…"


def _schema_issues(validator, obj, filename: str) -> list[Issue]:
    issues = []
    for index, error in enumerate(validator.iter_errors(obj)):
        if index >= MAX_SCHEMA_ERRORS_PER_FILE:
            issues.append(Issue(filename, "", "E_LIMIT", "additional schema errors omitted"))
            break
        issues.append(Issue(filename, pointer(error.absolute_path), "E_SCHEMA", _bounded_message(error.message)))
    return issues


def _merge_issues(issues: list[Issue]) -> list[Issue]:
    ordered = sorted(set(issues))
    if len(ordered) > MAX_DIAGNOSTICS:
        ordered = ordered[:MAX_DIAGNOSTICS] + [
            Issue("manifest.json", "", "E_LIMIT", "additional diagnostics omitted")]
    return ordered


def validate_pack(pack_dir: Path, repo_root: Path, *, capture: dict | None = None) -> list[Issue]:
    """Validate once; optionally capture the exact validated graph on success.

    The caller owns the snapshot; it is detached from on-disk JSON and no
    content data is reread as part of populating capture.
    """
    if capture is not None:
        capture.clear()
    pack_dir = Path(pack_dir).absolute()
    repo_root = Path(repo_root).absolute()
    issues: list[Issue] = []
    manifest_name = "manifest.json"
    try:
        import jsonschema
    except ImportError:
        return [Issue(manifest_name, "", "E_DEPENDENCY", "Install dependencies: python -m pip install -r tools/content/requirements.txt")]

    try:
        manifest_path = _safe_file(pack_dir, manifest_name, suffix=".json")
        manifest = _read_json(manifest_path)
        manifest_bytes = manifest_path.stat().st_size
    except (InputError, OSError) as exc:
        return [Issue(manifest_name, "", "E_MANIFEST", str(exc))]

    try:
        validator = _get_validator(repo_root, "manifest")
        issues.extend(_schema_issues(validator, manifest, manifest_name))
    except (InputError, jsonschema.exceptions.SchemaError) as exc:
        return [Issue("schemas/manifest.schema.json", "", "E_SCHEMA_SETUP", str(exc))]
    if issues:
        return _merge_issues(issues)
    if type(manifest["schema_version"]) is not int:
        return [Issue(manifest_name, "/schema_version", "E_SCHEMA", "schema_version must be a JSON integer")]
    if not ID_RE.fullmatch(manifest["id"]):
        return [Issue(manifest_name, "/id", "E_ID", "invalid ID")]
    if sum(len(files) for files in manifest["content"].values()) > MAX_CONTENT_FILES:
        return [Issue(manifest_name, "/content", "E_LIMIT", f"pack exceeds {MAX_CONTENT_FILES} content files")]

    registry = Registry()
    resources = {kind: manifest["resources"].get(kind, {}) for kind in RESOURCE_RULES}
    seen_files = {manifest_name.casefold()}
    total_bytes = manifest_bytes
    for kind in KINDS:
        files = manifest["content"][kind]
        try:
            validator = _get_validator(repo_root, SCHEMA_NAMES[kind])
        except (InputError, jsonschema.exceptions.SchemaError) as exc:
            issues.append(Issue(f"schemas/{SCHEMA_NAMES[kind]}.schema.json", "", "E_SCHEMA_SETUP", str(exc)))
            continue
        for index, relative in enumerate(files):
            if len(issues) >= MAX_DIAGNOSTICS:
                issues.append(Issue(manifest_name, "", "E_LIMIT", "additional files not checked due to diagnostics limit"))
                return _merge_issues(issues)
            location = pointer(("content", kind, index))
            canonical = relative.casefold()
            if canonical in seen_files:
                issues.append(Issue(manifest_name, location, "E_DUPLICATE_FILE", f"file already listed: {relative!r}"))
                continue
            seen_files.add(canonical)
            try:
                path = _safe_file(pack_dir, relative, suffix=".json")
                total_bytes += path.stat().st_size
                if total_bytes > MAX_TOTAL_JSON_BYTES:
                    issues.append(Issue(manifest_name, location, "E_LIMIT", f"total JSON input exceeds {MAX_TOTAL_JSON_BYTES} bytes"))
                    return _merge_issues(issues)
                record = _read_json(path)
            except (InputError, OSError) as exc:
                issues.append(Issue(manifest_name, location, "E_CONTENT_FILE", f"{relative!r}: {exc}"))
                continue
            errors = _schema_issues(validator, record, relative)
            issues.extend(errors)
            if errors:
                continue
            if not isinstance(record, dict) or not isinstance(record.get("id"), str) or not ID_RE.fullmatch(record["id"]):
                issues.append(Issue(relative, "/id", "E_ID", "invalid or missing typed ID"))
                continue
            identifier = record["id"]
            if PurePosixPath(relative).stem != identifier:
                issues.append(Issue(relative, "/id", "E_FILE_ID", "file basename must equal record ID"))
                continue
            if identifier in registry[kind]:
                issues.append(Issue(relative, "/id", "E_DUPLICATE_ID", f"duplicate {kind} ID {identifier!r}; first: {registry.files[kind][identifier]}"))
                continue
            registry[kind][identifier] = record
            registry.files[kind][identifier] = relative

    for kind, (prefixes, suffix) in RESOURCE_RULES.items():
        for alias, relative in sorted(resources.get(kind, {}).items()):
            if len(issues) >= MAX_DIAGNOSTICS:
                issues.append(Issue(manifest_name, "", "E_LIMIT", "additional resources not checked due to diagnostics limit"))
                return _merge_issues(issues)
            location = pointer(("resources", kind, alias))
            if not ID_RE.fullmatch(alias):
                issues.append(Issue(manifest_name, location, "E_ID", "invalid resource alias"))
                continue
            try:
                parts = _path_parts(relative)
                prefix = next((candidate for candidate in prefixes if parts[:len(candidate)] == candidate), None)
                if prefix is None:
                    raise InputError("resource path must be under " + " or ".join("/".join(p) + "/" for p in prefixes))
                _safe_file(repo_root, relative, suffix=suffix, prefix=prefix)
            except InputError as exc:
                issues.append(Issue(manifest_name, location, "E_RESOURCE_FILE", f"{relative!r}: {exc}"))

    if not issues:
        # Semantic checks are an independent, repository-owned module. An
        # absent checker is not silently treated as full validation.
        module_name = f"{__package__}.semantic" if __package__ else "semantic"
        try:
            semantic = importlib.import_module(module_name)
        except ModuleNotFoundError as exc:
            if exc.name == module_name:
                issues.append(Issue(manifest_name, "", "E_SEMANTIC_SETUP", "semantic validation module is missing"))
            else:
                raise
        else:
            try:
                issues.extend(semantic.validate_semantics(registry, resources, repo_root, manifest=manifest))
            except (OSError, UnicodeError, ValueError, RecursionError) as exc:
                issues.append(Issue(manifest_name, "", "E_SEMANTIC_INPUT", _bounded_message(str(exc))))
    media_root = pack_dir / "media"
    if not issues and (media_root.exists() or media_root.is_symlink()):
        try:
            if __package__:
                from . import media
            else:
                import media
            _, slots = media.catalog(pack_dir, repo_root)
            media.load(pack_dir, slots)
        except (OSError, ValueError, RuntimeError, KeyError, TypeError, RecursionError) as exc:
            issues.append(Issue("media/pack.json", "", "E_MEDIA", _bounded_message(str(exc))))
    if not issues and capture is not None:
        capture.update(manifest=manifest, registry=registry, resources=resources)
    return _merge_issues(issues)


def main(argv=None) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path, nargs="?", default=repo_root / "examples/content/first_pack")
    args = parser.parse_args(argv)
    issues = validate_pack(args.pack, repo_root)
    if issues:
        for issue in issues:
            location = issue.path if issue.path else "/"
            line = f"{issue.code} {issue.file}#{location}: {issue.message}"
            line = "".join(c if 32 <= ord(c) != 127 else f"\\u{ord(c):04x}" for c in line)
            # Backslash-replace protects Windows consoles with a narrow legacy encoding.
            if sys.stderr.encoding:
                line = line.encode(sys.stderr.encoding, errors="backslashreplace").decode(sys.stderr.encoding)
            print(line, file=sys.stderr)
        print(f"VALIDATION FAILED ({len(issues)} issue(s))", file=sys.stderr)
        return 1
    print("CONTENT VALIDATION PASSED")
    return 0


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
