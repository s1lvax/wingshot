#!/usr/bin/env bash
# Makes a release of the game for Windows and Linux: tests, exports, packs, signs, checks and tries it out.
#
#   tools/release.sh              builds the version written in project.godot (application/config/version)
#   tools/release.sh --publish    puts the built version on the internet. Asks first.
#
# The result is build/releases/<version> in the main checkout, whichever checkout this is run from: later releases need the
# earlier ones, so that players only download what has changed. docs/RELEASE.md has the rest.
#
# For a trial build (nothing of it can be published): RELEASES=folder KEY=key.pem ADDRESS=http://127.0.0.1:port and --no-tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export GODOT="${GODOT:-$HOME/.local/bin/godot}"
STARTER_GODOT="${STARTER_GODOT:-$GODOT}"        # see docs/RELEASE.md, "A new engine"
KEY="${KEY:-$HOME/.config/wingshot/update-key.pem}"
RELEASES="${RELEASES:-$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")/build/releases}"
address="$(sed -n 's/^address="\(.*\)"/\1/p' starter/update.cfg)"
version="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "project.godot has no version like 1.2.3"; exit 1; }
here="$RELEASES/$version"
engine() { nice -n 19 ionice -c3 timeout 900 "$@" 2>&1; }
say() { printf '\n%s\n' "$*"; }
stop() { echo "STOPPED: $*" >&2; exit 1; }

if [ "${1:-}" = "--publish" ]; then
	repo="$(sed -n 's|^https://github.com/\([^/]*/[^/]*\)/releases$|\1|p' <<< "$address")"
	[ -f "$here/build.json" ] || stop "$version is not built"
	[ -f "$here/tried" ] || stop "$version was not tested and tried out; build it without --no-tests"
	[ ! -f "$here/published" ] || stop "$version is out already"
	[ "$(cat "$here/commit")" = "$(git rev-parse HEAD)" ] || stop "$version was built from another commit"
	python3 tools/release/pack.py check "$RELEASES" "$version"
	ls -lh "$here/files"
	echo "This makes WINGSHOT $version public on https://github.com/$repo, and every player gets it at the next start."
	read -rp "Type $version to do it: " answer
	[ "$answer" = "$version" ] || stop "nothing was published"
	gh repo view "$repo" > /dev/null 2>&1 || gh repo create "$repo" --public --description "WINGSHOT"
	readme="$(base64 -w0 tools/release/public-readme.md)"
	old="$(gh api "repos/$repo/contents/README.md" --jq .sha 2> /dev/null)" || old=""      # when there is none it prints an error, not a hash
	# With a name of its own, or the account's e-mail address would stand in the public history
	gh api -X PUT "repos/$repo/contents/README.md" -f message="Readme" -f content="$readme" ${old:+-f sha="$old"} \
		-f "committer[name]=WINGSHOT" -f "committer[email]=wingshot@users.noreply.github.com" \
		-f "author[name]=WINGSHOT" -f "author[email]=wingshot@users.noreply.github.com" > /dev/null
	# A draft is invisible until every file is there. One that is still lying there is an upload that was cut off
	draft="$(gh release view "v$version" --repo "$repo" --json isDraft --jq .isDraft 2> /dev/null)" || draft=""
	[ "$draft" != true ] || gh release delete "v$version" --repo "$repo" --yes
	gh release create "v$version" --repo "$repo" --draft --title "WINGSHOT $version" --notes "" "$here"/files/*
	up="$(gh release view "v$version" --repo "$repo" --json assets --jq '[.assets[].size] | add')"
	[ "$up" = "$(cat "$here"/files/* | wc -c)" ] || stop "not every file arrived; look at the draft on GitHub"
	gh release edit "v$version" --repo "$repo" --draft=false --latest
	touch "$here/published"
	find "$RELEASES" -path "*/full/*.zip" ! -path "$here/*" -delete        # of earlier versions, 1.3 GB each time
	for i in $(seq 12); do      # what a player's starter will ask for
		if curl -sfL "$address/latest/download/manifest.txt" | cmp -s - "$here/files/manifest.txt"; then
			say "WINGSHOT $version is out and players get it. Now raise config/version in project.godot and commit it."
			exit
		fi
		sleep 5
	done
	stop "$version is uploaded, but players do not get it yet. Look at $address"
fi

[ ! -f "$here/published" ] || stop "$version is published; raise config/version in project.godot"
[ -f "$KEY" ] || stop "no signing key at $KEY"
work="$RELEASES/work"
rm -rf "${work:?}" "${here:?}"
mkdir -p "$work" "$here"

if [ "${1:-}" != "--no-tests" ]; then
	[ -z "$(git status --porcelain)" ] || stop "there are changes that are not committed"
	say "Tests"
	bash tests/run.sh
	python3 tools/release/test_starter.py
fi

say "Exporting $version"
engine "$GODOT" --headless --audio-driver Dummy --path . --import > "$work/import.log" || stop "import, see $work/import.log"
# The data is the same for both systems, so it is exported once
engine "$GODOT" --headless --audio-driver Dummy --path . --export-pack Linux "$work/game.zip" > "$work/export.log" || stop "export, see $work/export.log"
! grep -E "SCRIPT ERROR|Parse Error|^ERROR" "$work/export.log" || stop "the export has errors"
cp -r starter "$work/src"
[ -z "${ADDRESS:-}" ] || sed -i "s|^address=.*|address=\"$ADDRESS\"|" "$work/src/update.cfg"
[ -z "${ADDRESS:-}" ] || openssl pkey -in "$KEY" -pubout -out "$work/src/key.pub"
rm -rf "$work/src/.godot"
starter() { # engine, folder
	mkdir -p "$2"
	engine "$1" --headless --audio-driver Dummy --path "$work/src" --import > "$work/starter.log" || stop "starter, see $work/starter.log"
	for system in Linux:WINGSHOT.x86_64 Windows:WINGSHOT.exe; do
		engine "$1" --headless --audio-driver Dummy --path "$work/src" --export-release "${system%:*}" "$2/${system#*:}" > "$work/starter.log" || stop "starter, see $work/starter.log"
	done
	local code=0
	"$2/WINGSHOT.x86_64" --headless -- --self-test > "$work/self-test.log" 2>&1 || code=$?
	[ "$code" = 7 ] || stop "the starter does not pass its own test, see $work/self-test.log"
}
starter "$STARTER_GODOT" "$work/root"
if [ "$STARTER_GODOT" = "$GODOT" ]; then cp -r --reflink=auto "$work/root" "$work/engine"; else starter "$GODOT" "$work/engine"; fi

say "Packing"
export STARTER_ENGINE="$("$STARTER_GODOT" --version)"
nice -n 19 ionice -c3 python3 tools/release/pack.py make "$work" "$RELEASES" "$version" "$KEY"
git rev-parse HEAD > "$here/commit" 2> /dev/null || true

say "Checking the contents"
nice -n 19 ionice -c3 python3 tools/release/pack.py check "$RELEASES" "$version" || stop "something would go out that must not"

say "Trying it out"
bash tools/release/try.sh "$here/full/WINGSHOT-linux-full.zip" "$work" || stop "the built game does not start"
[ "${1:-}" = "--no-tests" ] || [ -n "${ADDRESS:-}" ] || touch "$here/tried"
rm -rf "${work:?}"
say "WINGSHOT $version is in $here. To upload: $(du -ch "$here"/files/* | tail -1 | cut -f1)"
du -h "$here"/files/*.zip "$here"/full/*.zip | sed 's|/.*/||'
