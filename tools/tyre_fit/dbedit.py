"""Small, format-preserving editor for the vehicle parameter DBs (technical-researcher use under an ADR).

Keeps each file's own layout (2-space indent, LF or CRLF, trailing newline or not) so diffs show only the
entries that changed. Never invents a value: callers pass value, status, ref and notes explicitly.
"""
import json


class Db:
    def __init__(self, path):
        self.path = path
        raw = open(path, encoding="utf-8", newline="").read()
        self.crlf = "\r\n" in raw
        self.trailing = raw.endswith("\n")
        self.data = json.loads(raw)

    def entry(self, dotted):
        group, key = dotted.split(".", 1)
        return self.data["parameters"][group][key]

    def set(self, dotted, **fields):
        e = self.entry(dotted)
        for k, v in fields.items():
            e[k] = v
        return e

    def log(self, entry):
        v = self.data["vehicle"]
        if "change_log" in v:
            v["change_log"].append(entry)
        v["updated"] = entry["date"]

    def save(self):
        text = json.dumps(self.data, indent=2, ensure_ascii=False)
        if self.crlf:
            text = text.replace("\n", "\r\n")
        if self.trailing:
            text += "\r\n" if self.crlf else "\n"
        with open(self.path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
