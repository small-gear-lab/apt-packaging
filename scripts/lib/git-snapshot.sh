# Fetch the source of one pinned commit of a public GitHub repository and check it, for packages that follow a branch (the head of
# master) because upstream has no release newer than what Ubuntu ships. Sourced by the build.sh scripts of packaging/ (needs gh-public.sh).
#
#   snapshot_fetch <owner/repo> <commit> <sha256> <file>
#
# Downloads https://github.com/<owner>/<repo>/archive/<commit>.tar.gz to <file> (kept if it is already there) and fails unless
#   1. the sha256 of the file is <sha256> (the pin: the commit id alone would not catch a tarball that GitHub builds differently), and
#   2. the commit id embedded in the tarball is <commit>, and
#   3. GitHub knows <commit> (public API, no login); its committer date (UTC, YYYYMMDD) is printed as "snapshot date: ..." so that the
#      version in debian/changelog (`<last release>+git<date>.<7 characters of the commit>`) can be compared with it.
#
# To move to a newer commit: put the new commit id and date in build.sh, run it once with SGL_SNAPSHOT_SHA256=skip to see the sha256
# it prints, write that in build.sh, and bump debian/changelog. The version must keep rising: a later date, `+git` before the date.
. "$(dirname "${BASH_SOURCE[0]}")/download.sh"
snapshot_fetch() {
    local repo=$1 commit=$2 sha256=$3 file=$4 embedded got date
    [ -f "$file" ] || sgl_download "https://github.com/$repo/archive/$commit.tar.gz" "$file" || return 1
    got=$(sha256sum "$file" | cut -d' ' -f1)
    if [ "${SGL_SNAPSHOT_SHA256:-}" = skip ]; then
        echo "sha256 of $file: $got"
    elif [ "$got" != "$sha256" ]; then
        echo "sha256 of $file is $got, expected $sha256" >&2
        return 1
    fi
    # get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
    embedded=$(set +o pipefail; gzip -dc "$file" | git get-tar-commit-id)
    if [ "$embedded" != "$commit" ]; then
        echo "source tarball commit $embedded != $commit" >&2
        return 1
    fi
    date=$(ghapi "repos/$repo/commits/$commit" '.commit.committer.date[0:10] | gsub("-"; "")')
    [ -n "$date" ] || { echo "GitHub does not know commit $commit of $repo" >&2; return 1; }
    echo "source ok: $repo $commit"
    echo "snapshot date: $date"
}
