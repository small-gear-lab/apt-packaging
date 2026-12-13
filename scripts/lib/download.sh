# sgl_download <url> <file>: fetch a file, with aria2c when there is one (retries, and it resumes a partial file where the server accepts a Range
# request: release assets, CDNs, Ubuntu's archive), otherwise curl. GitHub's tag archives (codeload.github.com) do not: they are made on the fly, with
# no Content-Length and no Range, so a transfer that ends early cannot be told from a complete one and cannot be resumed. The callers check a sha256
# (or gzip -t) and fetch again; that is what protects them, not this function.
sgl_download() {
    local url=$1 out=$2
    mkdir -p "$(dirname "$out")"
    if command -v aria2c >/dev/null 2>&1; then
        env -u LD_LIBRARY_PATH aria2c -q -c --max-tries=5 --retry-wait=5 --connect-timeout=30 --timeout=60 -x4 -s4 \
            --allow-overwrite=true --auto-file-renaming=false -d "$(dirname "$out")" -o "$(basename "$out")" "$url"
    else
        env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL --retry 5 --retry-all-errors -o "$out" "$url"
    fi
}
# sgl_download_discard <file>: remove a file and aria2's control file beside it
sgl_download_discard() { rm -f "$1" "$1.aria2"; }
