"""Workshop operations for optional, campaign-local media packs."""
import json
from pathlib import Path
import tempfile

from tools.content import media
from tools.content.validate import _safe_file
from tools.creator.editor import replace_file
from tools.creator.workshop import exclusive


def update(app, data, payload=b""):
    action = data["action"]
    with exclusive(app.repo):
        pack = app.source(data["folder"])
        pack_id, slots = media.catalog(pack, app.repo)
        index, files, version = media.load(pack, slots)

        def summary():
            return dict(id=pack_id, catalog=slots, slots=index["slots"], revision=version,
                        size=sum(map(len, files.values())))

        if action == "media":
            return summary()
        if data.get("revision") != version:
            raise ValueError("资源包已变化，请重新打开资源管理。")
        if action == "export_media":
            return media.archive(index, files)
        key = data.get("key", "")
        entries = index["slots"]
        if action == "get_media":
            return files[entries[key]["file"]]
        if action == "import_media":
            index, files = media.unpack(payload, slots)
        elif key not in slots:
            raise ValueError("资源位置不存在")
        elif action == "reset_media":
            entries.pop(key, None)
        elif action == "set_media":
            ext = ".png" if "size" in slots[key] else ".wav"
            name = media.digest(payload) + ext
            files[name] = payload
            entries[key] = dict(file=name, label=data["label"], credit=data["credit"])
        else:
            raise ValueError("无效的资源操作")
        files = media.validate(index, slots, files.__getitem__)
        raw = (json.dumps(index, ensure_ascii=False, indent=2) + "\n").encode()
        media.parse(raw)
        root = pack / "media"
        root.mkdir(exist_ok=True)
        media.directory(root)
        ignore = root / ".gdignore"
        if not ignore.exists():
            ignore.touch(exist_ok=False)
        # Immutable blobs first. An interrupted write cannot break the old index.
        for name, body in files.items():
            path = root / name
            if path.exists() or path.is_symlink():
                existing = _safe_file(root, name, suffix=path.suffix)
                if existing.stat().st_size != len(body) or existing.read_bytes() != body:
                    raise ValueError("已有同名文件内容不符，请核对 " + name)
            else:
                replace_file(path, body)
        manifest = root / "pack.json"
        if manifest.exists() or manifest.is_symlink():
            current = _safe_file(root, "pack.json", suffix=".json")
            old = current.read_bytes()
            if media.digest(old) != version:
                raise ValueError("清单已被外部修改，请重新打开资源管理。")
            backup = Path(tempfile.mkdtemp(prefix="media_backup_", dir=app.repo / "tests/.runtime_saves"))
            (backup / "pack.json").write_bytes(old)
        elif version:
            raise ValueError("清单已移走，请重新打开资源管理。")
        replace_file(manifest, raw)
        version = media.digest(raw)
        return summary()
