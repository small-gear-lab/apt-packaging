# Read-only access to the public data of GitHub (release and tag information, release assets), with no login.
# Sourced by the build.sh scripts of packaging/ in place of `gh api` and `gh release download`, which need a token that the
# build container must not have (see docs/README.md, "Building in a container of a release"). Everything the scripts ask
# for is public. The API allows 60 unauthenticated requests an hour from one address, a build asks for a few. If
# GH_TOKEN is set (not in the container) it is used, which lifts the limit.
#
#   ghapi <endpoint> [jq filter]      GET https://api.github.com/<endpoint>; the jq filter prints raw strings, like gh api --jq
#   ghdl <owner/repo> <tag> <asset> <file|->    the release asset to <file> (overwritten), or to the standard output
#
# `curl` is the system's: a curl from a LD_LIBRARY_PATH of the login shell would not do.
ghapi() {
    local endpoint=$1 filter=${2:-.} auth=()
    [ -z "${GH_TOKEN:-}" ] || auth=(-H "Authorization: Bearer $GH_TOKEN")
    env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -H 'Accept: application/vnd.github+json' \
        -H 'X-GitHub-Api-Version: 2022-11-28' ${auth[@]+"${auth[@]}"} "https://api.github.com/$endpoint" \
        | jq -r "$filter"
}

ghdl() {
    local repo=$1 tag=$2 asset=$3 out=$4 url
    url="https://github.com/$repo/releases/download/$tag/$asset"
    if [ "$out" = - ]; then
        env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL "$url"
    else
        env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$out" "$url"
    fi
}
