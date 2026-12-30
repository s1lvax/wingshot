# Community Packs & Maps (R2 CDN)

WINGSHOT hosts approved community skin packs and custom maps on Cloudflare R2 (`wingshot-community`) behind `https://api.wingshot.online`. Bandwidth egress is free, so players and contributors can share packs without paying server transfer costs.

## Endpoints

- `GET https://api.wingshot.online/api/community/manifest` returns the live catalog JSON (`schema`, `updated_at`, `packs`, `maps`).
- `GET https://api.wingshot.online/community/<path>` streams the requested asset directly from R2 with `ETag` and `Cache-Control: public, max-age=3600`.

## Manifest Schema

```json
{
  "schema": 1,
  "updated_at": "2026-12-29T22:00:00Z",
  "packs": [
    {
      "id": "azulejo-night",
      "name": "Azulejo Night",
      "author": "handle",
      "version": "1.0.0",
      "license": "CC0-1.0",
      "description": "High-contrast blue and brass finish preset.",
      "url": "https://api.wingshot.online/community/packs/azulejo-night-1.0.0.zip",
      "sha256": "<64-char lowercase hex>",
      "size_bytes": 123456
    }
  ],
  "maps": [
    {
      "id": "courtyard-01",
      "name": "Courtyard",
      "author": "handle",
      "version": "1.0.0",
      "license": "CC0-1.0",
      "modes": ["ffa", "snd"],
      "description": "Compact two-lane courtyard tuned for wall-run angles.",
      "url": "https://api.wingshot.online/community/maps/courtyard-01-1.0.0.pck",
      "sha256": "<64-char lowercase hex>",
      "size_bytes": 987654
    }
  ]
}
```

## Rules for Contributors

1. **Licenses:** Code submissions must be MIT-licensed. Art, textures, audio, and map assets must be CC0 or MIT compatible (no copyrighted material from other games).
2. **Integrity:** Every hosted file must include its SHA-256 digest and byte size in `manifest.json`.
3. **No executables:** Community packs may only contain shaders, textures, audio, JSON presets, or Godot `.pck` resource packs. Do not bundle native scripts or binaries.
4. **How to submit:** Open a pull request or issue at `https://github.com/s1lvax/wingshot` with screenshots, license notes, and your source files. Once reviewed, maintainers upload the verified archive to R2 and update `manifest.json`.
