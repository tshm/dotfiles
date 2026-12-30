#!/usr/bin/env python3
import base64
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlparse, unquote

GITHUB_LATEST_RE = re.compile(
    r"^https://github\.com/([^/]+)/([^/]+)/releases/latest/download/([^/?#]+)$"
)
GITHUB_TAG_RE = re.compile(
    r"^https://github\.com/([^/]+)/([^/]+)/releases/download/([^/]+)/([^/?#]+)$"
)
PIN_RE = re.compile(
    r'(?m)^[ \t]*(version|url|hash|sha256|x86_64-linux|aarch64-linux)[ \t]*=[ \t]*'
    r'"([^"\n]+)"[ \t]*;[ \t]*(?:#.*)?$'
)


def fetch_json(url):
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": "dotfiles-apphash-updater",
        },
    )
    if req.host == "api.github.com" and (token := os.getenv("GH_TOKEN")):
        req.add_unredirected_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=30) as response:
        return json.load(response)


def sha256_hex_to_sri(digest):
    if not re.fullmatch(r"sha256:[0-9a-fA-F]{64}", digest):
        raise ValueError(f"unsupported digest format: {digest}")

    raw_hash = bytes.fromhex(digest.removeprefix("sha256:"))
    return "sha256-" + base64.b64encode(raw_hash).decode("ascii")


def github_asset_digest(owner, repo, release, asset_name):
    for asset in release.get("assets", []):
        if asset.get("name") == asset_name:
            digest = asset.get("digest")
            if not digest:
                raise RuntimeError(
                    f"GitHub release asset {owner}/{repo}:{asset_name} has no digest field"
                )
            return sha256_hex_to_sri(digest)

    raise RuntimeError(f"asset {asset_name!r} not found in {owner}/{repo} release")


def github_pins(url, version):
    tagged = GITHUB_TAG_RE.fullmatch(url)
    latest = GITHUB_LATEST_RE.fullmatch(url)
    if not (tagged or latest):
        raise RuntimeError(
            f"no published sha256 metadata known for {urlparse(url).netloc}; refusing to download the binary"
        )

    if tagged:
        owner, repo, tag, asset = tagged.groups()
        tag = unquote(tag)
    else:
        owner, repo, asset = latest.groups()
        tag = None

    endpoint = "latest"
    if tag and tag != "v${version}":
        endpoint = "tags/" + tag.replace("${version}", version)
    release = fetch_json(f"https://api.github.com/repos/{owner}/{repo}/releases/{endpoint}")
    if tag == "v${version}":
        latest_tag = release.get("tag_name", "")
        if not re.fullmatch(r"v[0-9A-Za-z][0-9A-Za-z.+_-]*", latest_tag):
            raise RuntimeError(f"cannot parse GitHub release tag {latest_tag!r}")
        version = latest_tag[1:]
    name = unquote(asset).replace("${version}", version)
    return {"version": version, "hash": github_asset_digest(owner, repo, release, name)}


def herdr_pins():
    release = fetch_json("https://releases.herdr.dev/core/latest.json")
    version = release.get("version", "")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise RuntimeError(f"invalid Herdr Core version: {version!r}")

    pins = {"version": version}
    for arch in ("x86_64", "aarch64"):
        target = f"linux-{arch}"
        digest = release.get("targets", {}).get(target, {}).get("sha256", "")
        if not re.fullmatch(r"[0-9a-f]{64}", digest):
            raise RuntimeError(f"missing or invalid Herdr Core hash for {target}")
        pins[f"{arch}-linux"] = digest
    return pins


def update_file(path):
    original = path.read_text()
    herdr = path.name == "herdr-core.nix"
    required = ("version", "x86_64-linux", "aarch64-linux") if herdr else ("version", "url", "hash")
    fields = {}
    for match in PIN_RE.finditer(original):
        key = "hash" if match[1] == "sha256" else match[1]
        if key in fields:
            raise RuntimeError(f"{path}: expected one {key} assignment")
        fields[key] = match
    for key in required:
        if key not in fields:
            raise RuntimeError(f"{path}: missing {key} assignment")

    pins = herdr_pins() if herdr else github_pins(fields["url"][2], fields["version"][2])
    updated = original
    # Replace from the end so earlier offsets remain valid.
    for key, match in reversed(fields.items()):
        if key in pins and pins[key] != match[2]:
            start, end = match.span(2)
            updated = updated[:start] + pins[key] + updated[end:]
    if updated != original:
        path.write_text(updated)
    if herdr:
        print(f"Herdr Core {pins['version']} in {path}")
    else:
        print(f"Hash set in {path}: {pins['hash']}")


def main(argv):
    if len(argv) != 2:
        print(f"usage: {argv[0]} <homes/apps/*.nix>", file=sys.stderr)
        return 2

    try:
        update_file(Path(argv[1]))
    except (RuntimeError, ValueError, urllib.error.URLError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
