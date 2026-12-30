# Contributing to WINGSHOT

Thank you for stopping by. You do not need permission to report a bug, suggest a tweak, improve a map, or send a pull request.

## Getting Started

1. Fork `https://github.com/s1lvax/wingshot` and clone your fork.
2. Install **Godot 4.8+**.
3. Open the project in Godot, or launch it from a terminal with `./play.sh`.

## Running Tests

Always isolate your test data directory so your personal saves and settings stay safe:

```bash
export XDG_DATA_HOME=/tmp/wingshot-test-xdg
mkdir -p "$XDG_DATA_HOME"
bash tests/run.sh --only test_ui.gd
```

Pick relevant suites for the area you changed (`movement`, `holds`, `bullet_cam`, `lobby`, `ui_wave2`, `progression`, `loadouts_perks`, `net_hardening`).

## Sending Changes

- Keep pull requests small and focused on one fix or feature.
- Explain what changed and how you tested it.
- Include a screenshot or short clip for visual, map, animation, or UI changes.
- Do not commit secrets, tokens, personal photos, or large temporary renders.
- Use original work you own or CC0/permissively licensed third-party assets and add attribution to `assets/CREDITS-third-party.md`.

## Contribution License

By submitting a pull request, patch, or asset to WINGSHOT, you confirm that you have the right to contribute it and grant WINGSHOT (`s1lvax`) a perpetual, worldwide, irrevocable, royalty-free license to include, modify, and ship your contribution under the [WINGSHOT Source-Available License](LICENSE).

## Ideas & Bug Reports

Open an issue on GitHub with steps to reproduce, your OS, and whether you were playing solo, hosting, or connected to a dedicated server. Small improvements and first-time contributions are welcome.
