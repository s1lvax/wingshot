# Releases and updates

`tools/release.sh` makes a release of the version written in `project.godot` (`application/config/version`, the only place).
It takes about ten minutes: tests, export, packing, signing, a check of the contents, and a start of the finished build.
The result is `build/releases/<version>` in the main checkout. Nothing leaves the computer.

    files/     what `--publish` uploads: a small zip per system with only the starter (about 30 MB), the signed list, and the
               packs that are new in this version
    full/      a zip per system with the whole game (about 700 MB), to try out or to hand over on a stick

`tools/release.sh --publish` puts that version on the releases page. It shows the files, asks for the version number to be
typed, uploads everything as a draft and makes it public in one step. Players get it at the next start of the game.

## A new version

1. `tools/release.sh`
2. Try `build/releases/<version>/full/WINGSHOT-linux-full.zip`.
3. `tools/release.sh --publish`
4. Raise `config/version` in `project.godot` at once (0.1.0 to 0.1.1) and commit. The source is then ahead of what players have,
   and the number says so. To play with friends, start the released game: they cannot join a version that is not out.

A bad version is taken back by publishing a higher number with the old code in it. Players never go to a lower number.

## What a player has

    WINGSHOT.exe, WINGSHOT.pck     the starter (the folder starter/ here): looks for a new version, brings it in, starts the game
    README.txt
    data/WINGSHOT.exe, .pck        the game: the engine; all scripts, scenes, maps
    data/packs/*.pck               models, textures, sounds: one pack per weapon and finish, character, prop, texture, voice language
    data/manifest.txt              the signed list of all files of this version

An update downloads the packs that changed and nothing else: 1 to 2 MB for a change of code. The starter checks signature and
hashes, puts the files in place, and goes back to the version before when the new one does not show its menu twice in a row.
How it does that is at the top of `starter/updater.gd`; `tools/release/test_starter.py` tries everything that can go wrong.

A host and a player must have the same version. Otherwise the player leaves before anything is exchanged and sees both numbers.
A server that runs all day looks for a new version when it starts, so start it again after a release.

## The key

Every list is signed with `~/.config/wingshot/update-key.pem`. It is not in the repository and must never be. **Keep a copy in a
safe place**: without it no installed game takes an update again, and whoever has it can send any program to every player.
The public half is `starter/key.pub`.

`~/.config/wingshot/private-words.txt` (one regular expression a line) lists more words that must not go out. The check always
looks for the account and computer name, the git name and address, home folders, e-mail addresses, keys and tokens.

## Rules

- Never delete an old release or its files: the lists of later versions point to files in earlier ones.
- `build/releases` has to stay: it is how the next release knows what players have. If it is lost, the next one is larger, no more.
- The address is one line in `starter/update.cfg`.
- `starter/roots.crt` is Mozilla's list of certificates from https://curl.se/ca/cacert.pem, for computers whose own list is too
  short. Get a new one about once a year, as it comes, never this computer's own list.

## A new engine

The game may move to a new engine at any time: that is one more file of about 30 MB in the update. The starter may not, because its own
program is running during the update and is never replaced. So after an engine change set `STARTER_GODOT` to the engine
that made the first release (`starter_engine` in `build/releases/<version>/build.json`), with its export templates installed.
`tools/release.sh` stops when this is forgotten.

## Windows

The programs are not signed with a certificate, so Windows says "unknown publisher" at the first start: More info, Run anyway.
On some new Windows 11 computers Smart App Control is on, and that blocks such programs without a way around it other than
turning it off in Windows Security. A certificate costs money every year and can be added later in the starter's export settings.
