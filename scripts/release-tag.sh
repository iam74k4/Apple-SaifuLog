#!/bin/sh
# リリースのタグ（v<MARKETING_VERSION>）を発行する・確かめる。
#
#   ./scripts/release-tag.sh push [--yes]            main の先頭にタグを打って push する（make tag）。
#                                                    push すると release.yml が走り、App Store の審査に出る
#   ./scripts/release-tag.sh dry-run                 push と同じ確認だけをする。何も打たない（make check-tag）
#   ./scripts/release-tag.sh check <タグ> [コミット]  そのタグでリリースしてよいか確かめる（release.yml）。
#                                                    コミットの既定は HEAD
#
# 確かめるのは次の 4 つ。手元の push と CI の check で同じものを通すので、手で打ったタグもここで止まる。
#   1. タグが vX.Y.Z の形
#   2. タグのコミットが origin/main の履歴にある
#   3. そのコミットの MARKETING_VERSION と CHANGELOG.md の先頭の見出しが、タグの版と同じ
#   4. 直前のタグの次の番号になっている（連番）。v1.2.3 の次は v1.2.4・v1.3.0・v2.0.0 のどれか
#
# 番号の「直前」は、手元ではなく origin にあるタグで決める。手元だけに残ったタグや、
# 取ってきていないタグに左右されないようにするため。
#
# 手元の macOS と CI のランナーの両方で動くよう、POSIX sh と git / sed / grep / sort / awk だけで書く。

set -eu

cd "$(dirname "$0")/.."

usage() {
  echo "usage: release-tag.sh push [--yes] | dry-run | check <vX.Y.Z> [<commit>]" >&2
  exit 2
}

fail() {
  # GitHub Actions では注釈（::error::）にすると、ログを開かなくても run の画面に理由が出る。
  if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    echo "::error title=release-tag::$1"
  else
    echo "error: $1" >&2
  fi
  exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# origin にある vX.Y.Z のタグの版を、小さい順に 1 行ずつ $work/versions に書く。ほかの形のタグは数えない。
# 標準出力で返さないのは、$( ) の中で fail すると、CI の注釈がそこに吸われて見えなくなるため。
load_versions() {
  git ls-remote --tags --refs origin 'v*' > "$work/refs" || fail "origin のタグを読めませんでした。"
  sed -n 's#^.*refs/tags/v\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$#\1#p' "$work/refs" \
    | sort -t. -k1,1n -k2,2n -k3,3n > "$work/versions"
}

# 直前の版 $1 の次に来てよい版を、空白区切りで出す。
next_versions() {
  echo "$1" | awk -F. '{ printf "%d.%d.%d %d.%d.0 %d.0.0\n", $1, $2, $3 + 1, $1, $2 + 1, $1 + 1 }'
}

# コミット $1 の Config/Base.xcconfig と CHANGELOG.md を取り出す。チェックアウトしている
# ブランチ（ふだんは develop）ではなく、タグを打つコミットの中身を見るため。
extract() {
  git show "$1:Config/Base.xcconfig" > "$work/Base.xcconfig" 2>/dev/null \
    || fail "コミット $1 に Config/Base.xcconfig がありません（main にまだリリースの中身が無い）。"
  git show "$1:CHANGELOG.md" > "$work/CHANGELOG.md" 2>/dev/null \
    || fail "コミット $1 に CHANGELOG.md がありません。"
}

# タグ $1 でコミット $2（SHA）をリリースしてよいか。
check() {
  tag=$1
  sha=$2

  printf '%s\n' "$tag" | grep -Eq '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' \
    || fail "タグ「${tag}」は vX.Y.Z の形（先頭に 0 を付けない 3 つの整数）ではありません。"
  version=${tag#v}

  git merge-base --is-ancestor "$sha" refs/remotes/origin/main \
    || fail "コミット ${sha} は main の履歴にありません。タグは main へマージしてから打ってください。"

  extract "$sha"
  got=$(./scripts/check-version.sh --print --xcconfig "$work/Base.xcconfig") || { echo "$got"; exit 1; }
  [ "$got" = "$version" ] \
    || fail "タグ ${tag} と MARKETING_VERSION（${got}）が食い違っています。"
  ./scripts/check-version.sh --xcconfig "$work/Base.xcconfig" --changelog "$work/CHANGELOG.md"

  load_versions
  # 自分自身（CI では、push されたこのタグがもう origin にある）は除いて比べる。
  latest=$(grep -Fxv "$version" "$work/versions" | tail -n 1 || true)
  if [ -z "$latest" ]; then
    echo "OK: 最初のリリースのタグです（${tag}）。"
    return
  fi
  for next in $(next_versions "$latest"); do
    if [ "$next" = "$version" ]; then
      echo "OK: v${latest} の次の番号です（${tag}）。"
      return
    fi
  done
  fail "${tag} は連番になっていません。最新のタグは v${latest} なので、次は $(next_versions "$latest" | sed 's/^/v/; s/ /・v/g') のどれかです。"
}

# main の先頭に打つタグを決めて確かめる。tag と sha を残す。
plan() {
  git fetch --quiet origin '+refs/heads/main:refs/remotes/origin/main' || fail "origin の main を取ってこられませんでした。"
  sha=$(git rev-parse --verify --quiet 'refs/remotes/origin/main^{commit}') || fail "origin/main がありません。"
  extract "$sha"
  version=$(./scripts/check-version.sh --print --xcconfig "$work/Base.xcconfig") || { echo "$version"; exit 1; }
  tag="v$version"

  load_versions
  if grep -Fxq "$version" "$work/versions"; then
    fail "${tag} は提出済み（タグあり）です。タグは打ち直しません。次の版を出すなら、MARKETING_VERSION（Config/Base.xcconfig）と CHANGELOG.md の先頭の見出しを上げて main へ入れてください。"
  fi
  check "$tag" "$sha"
  if git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null; then
    fail "手元にだけ ${tag} があります（origin には無い）。中身を確かめて git tag -d ${tag} で消してから、やり直してください。"
  fi
  echo
  echo "タグ:     $tag"
  echo "コミット: $(git log -1 --format='%h %s（%cd）' --date=short "$sha")"
}

[ $# -ge 1 ] || usage
command=$1
shift

case "$command" in
  check)
    { [ $# -ge 1 ] && [ $# -le 2 ]; } || usage
    sha=$(git rev-parse --verify --quiet "${2:-HEAD}^{commit}") || fail "コミット ${2:-HEAD} が見つかりません。"
    check "$1" "$sha"
    ;;
  dry-run)
    [ $# -eq 0 ] || usage
    plan
    echo "確認だけで終わります（タグは打っていません）。"
    ;;
  push)
    yes=false
    if [ $# -eq 1 ] && [ "$1" = --yes ]; then yes=true; elif [ $# -ne 0 ]; then usage; fi
    plan
    if [ "$yes" != true ]; then
      # push した時点で審査まで自動で進み、タグは打ち直さない。押し間違いで出さないように聞く。
      [ -t 0 ] || fail "端末でないところから打つときは --yes（make tag YES=1）を付けてください。"
      printf '%s を push します。App Store の審査に出ます。よければ版（%s）を入力: ' "$tag" "$version"
      read -r answer
      [ "$answer" = "$version" ] || fail "取りやめました（タグは打っていません）。"
    fi
    git tag -a "$tag" "$sha" -m "SaifuLog $tag"
    if ! git push origin "refs/tags/$tag"; then
      # 手元にだけ残すと、次に打つときの邪魔になる。
      git tag -d "$tag" >/dev/null
      fail "${tag} を push できませんでした（手元のタグは消しました）。"
    fi
    echo "${tag} を打ちました。進み具合は Actions → release で見られます。"
    echo "このあと develop の MARKETING_VERSION と CHANGELOG.md の先頭の見出しを、次の版に上げてください。"
    ;;
  *) usage ;;
esac
