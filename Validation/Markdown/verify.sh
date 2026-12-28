#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/markdown-validation.XXXXXX")"
trap 'rm -rf "$work"' EXIT
swift --version
swift -print-target-info | grep -q '"swiftCompilerTag": "swift-6.4.1-RELEASE"'
# Reuse the portable fixture's target settings with the article as its entry point.
cp "$root/Validation/EmbeddedStateStore/Package.swift" "$work/"
mkdir -p "$work/Sources/SwiftHTML" "$work/Sources/EmbeddedStateStoreValidation"
rsync -a --exclude=Preview "$root/Sources/SwiftHTML/" "$work/Sources/SwiftHTML/"
cp "$root/Validation/Markdown/Article.swift" "$work/Sources/EmbeddedStateStoreValidation/"
unset SWIFT_HTML_EMBEDDED SWIFT_HTML_UNICODE_TABLES
for sdk in swift-6.4.1-RELEASE_wasm swift-6.4.1-RELEASE_wasm-embedded; do
    echo "$sdk wasm32-unknown-wasip1"
    if [[ "$sdk" == *-embedded ]]; then
        export SWIFT_HTML_EMBEDDED=1
        resources="$(swift sdk configure --show-configuration "$sdk" wasm32-unknown-wasip1 |
            awk '/^swiftResourcesPath:/ { print $2 }')"
        export SWIFT_HTML_UNICODE_TABLES="$resources/embedded/wasm32-unknown-wasip1/libswiftUnicodeDataTables.a"
        test -f "$SWIFT_HTML_UNICODE_TABLES"
    fi
    args=(--package-path "$work" --scratch-path "$work/$sdk" -c release --swift-sdk "$sdk")
    timeout 210 swift build "${args[@]}" --disable-index-store -Xswiftc -Osize
    bin="$(swift build "${args[@]}" --show-bin-path)"
    timeout 25 node - "$bin/EmbeddedStateStoreValidation.wasm" <<'JS'
const { WASI } = require("node:wasi")
const wasi = new WASI({ version: "preview1", args: ["article"] })
const moduleBytes = require("node:fs").readFileSync(process.argv[2])
const instance = new WebAssembly.Instance(new WebAssembly.Module(moduleBytes), wasi.getImportObject())
process.exitCode = wasi.start(instance)
JS
done
