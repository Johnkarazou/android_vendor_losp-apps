#!/usr/bin/env bash
# Update the prebuilt app-store APKs (F-Droid, Aurora Store) to the version f-droid.org suggests, and verify them.
#
# Usage: ./update-apks.sh [--check]
#   --check  only print current vs suggested versions, download nothing.
#
# Each APK must match the SHA-256 listed in the f-droid.org index and be signed by the pinned
# certificate below; otherwise nothing is replaced. Needs curl, python3 and apksigner
# (on PATH, or from a built LOSP tree: out/host/linux-x86/bin/apksigner).
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

REPO=https://f-droid.org/repo
API=https://f-droid.org/api/v1/packages

# module  package  signer certificate SHA-256 (pinned)
APPS=(
    "FDroid org.fdroid.fdroid 43238d512c1e5eb2d6569f4a3afbf5523418b82e0a3ed1552770abb9a9c9ccab"
    "AuroraStore com.aurora.store 5c83c7672b929955dc0a1db89a5e6ae4389e2eae7ec939956041694e5815f532"
)

CHECK_ONLY=false
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=true

APKSIGNER=$(command -v apksigner || true)
if [[ -z "$APKSIGNER" ]]; then
    for p in ../../out/host/linux-x86/bin/apksigner ../../prebuilts/sdk/tools/linux/bin/apksigner; do
        [[ -x "$p" ]] && APKSIGNER=$(readlink -f "$p") && break
    done
fi
[[ -n "$APKSIGNER" ]] || { echo "apksigner not found" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if [[ "$CHECK_ONLY" == false ]]; then
    echo "Fetching f-droid.org index..."
    curl -fsSL "$REPO/index-v2.json" -o "$TMP/index-v2.json"
fi

for app in "${APPS[@]}"; do
    read -r module pkg signer <<< "$app"
    current=$(cat "$module/.version_code" 2>/dev/null || echo none)
    suggested=$(curl -fsSL "$API/$pkg" | python3 -c 'import json,sys; print(json.load(sys.stdin)["suggestedVersionCode"])')
    echo "$module ($pkg): current $current, suggested $suggested"
    [[ "$CHECK_ONLY" == true || "$current" == "$suggested" ]] && continue

    read -r file sha name < <(python3 - "$TMP/index-v2.json" "$pkg" "$suggested" <<'EOF'
import json, sys
index, pkg, code = sys.argv[1], sys.argv[2], int(sys.argv[3])
versions = json.load(open(index))["packages"][pkg]["versions"]
for v in versions.values():
    if v["manifest"]["versionCode"] == code:
        print(v["file"]["name"].lstrip("/"), v["file"]["sha256"], v["manifest"]["versionName"])
        break
else:
    sys.exit(f"{pkg} {code} not in index")
EOF
    )

    curl -fsSL "$REPO/$file" -o "$TMP/$module.apk"
    echo "$sha  $TMP/$module.apk" | sha256sum -c --quiet - || { echo "$module: SHA-256 mismatch" >&2; exit 1; }
    got=$("$APKSIGNER" verify --print-certs "$TMP/$module.apk" 2>/dev/null |
        sed -n 's/^.*[Ss]igner.*certificate SHA-256 digest: //p' | sort -u | tr '\n' ' ' | sed 's/ $//')
    [[ "$got" == "$signer" ]] || { echo "$module: signer $got is not the pinned $signer" >&2; exit 1; }

    mkdir -p "$module"
    mv "$TMP/$module.apk" "$module/$module.apk"
    echo "$suggested" > "$module/.version_code"
    echo "$module: updated to $name ($suggested)"
done
