<div align="center">

<h1>🌊 XiaojuWorld · Sea Breeze & Starlight (0170 Royal Edition · v28)</h1>

<p>
  <b>A Cozy, Zero-Pressure Open-World Bay Resort, Waterfront Ancient Bazaar & Sky-Island Archipelago — Refactored into 100% Readable GDScript (<code>0 .gdc</code>) on Godot 4.7.2 (Forward Mobile + D3D12)</b>
</p>

<p>
  <a href="README.md">简体中文</a> | <b>English</b>
</p>

<p>
  <a href="#-quick-start--downloads">Download & Play</a> ·
  <a href="#-six-seamless-world-sectors--166-landmarks">World Panorama</a> ·
  <a href="#-gameplay--interactive-systems">Gameplay</a> ·
  <a href="#-architecture--verified-benchmarks">Architecture & Benchmarks</a> ·
  <a href="docs/BUILD.md">Build from Source</a>
</p>

<p>
  <img src="https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=flat-square&logo=godotengine&logoColor=white" alt="Godot 4.7.2">
  <img src="https://img.shields.io/badge/Renderer-Forward%20Mobile%20%2B%20D3D12-1B4965?style=flat-square" alt="D3D12 Forward Mobile">
  <img src="https://img.shields.io/badge/GDScript-154%20Scripts%20%C2%B7%200%20.gdc-2A9D8F?style=flat-square" alt="Pure GDScript">
  <img src="https://img.shields.io/badge/Release-v28%20(Bazaar%20V8)-C9973B?style=flat-square" alt="Release v28">
  <img src="https://img.shields.io/badge/License-MIT%20%2B%20CC%20BY--NC--SA%204.0-5C6B73?style=flat-square" alt="License">
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-night.webp">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/hero-day.webp">
  <img src="docs/media/hero-day.webp" alt="XiaojuWorld D3D12 Panorama: Seafront Station and 118m Haien Fairytale Castle" width="100%">
</picture>

<p><sub>▲ Live D3D12 captures (1600×900, 2x MSAA) that automatically adapt between sunlit bay views and aurora night skies based on your GitHub theme</sub></p>

</div>

---

## ✨ Live Gameplay Captures

<table align="center">
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-sky-sword.webp" alt="Sword Flight" width="100%">
      <br><b>Sky Sword Flight · 5 Ascent Routes</b><br>
      <sub>Soar through wind-boost rings, water pillars, and whale ferries up to floating sky palaces</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-bazaar-night.webp" alt="Cangming Bazaar Night Fair" width="100%">
      <br><b>Cangming Ancient Bazaar V8</b><br>
      <sub>60 traditional waterfront buildings, glowing sails, and synchronized sky-lantern shows</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-haien-coaster.webp" alt="Haien Coaster Over the Sea" width="100%">
      <br><b>Haien Coaster · Aurora Coastline</b><br>
      <sub>Ride 7 unrestricted 360° attractions around a 200,000 m² coastal theme park</sub>
    </td>
  </tr>
</table>

---

## 🏮 Project Craftsmanship & Open-Source Ethos

**XiaojuWorld (0170 Royal Edition)** began as a large fan-made open-world sandbox packed with compiled `.gdc` bytecode and unorganized scene chunks. Across the `v25 → v28` architectural overhaul, we achieved three goals without sacrificing a single landmark or experience:

1. **100% Pure Readable GDScript (`0 .gdc`, `0 .gd.remap`)**: Every sector streamer, physics/passability fix, dialogue journal, interactive atlas, ride controller, and bazaar simulation was rewritten into **154 clean source scripts** and **232 native `.scn` scenes**.
2. **Full World Preservation & Strict Privacy Separation**: Following the release standard *"zero removed world content, zero leaked personal data,"* the official playable builds preserve **all 6 seamless sectors, 166 Star Atlas landmarks, 60 Bazaar buildings, the 118 m Haien Castle, and all 12 built-in `.ogv` audiovisual showcases**, while completely stripping personal `UserMedia/` and local save directory `userdata/`.
3. **~15× Faster Cold Start on Integrated GPUs**: With `WorldSectorStreamer` Tier 0 / Tier 1 sliced streaming and pre-baked binary caches, cold startup dropped from `77.56 s` (`v23`) to **`5.156 s` (`4.477 s` EXE smoke)**, maintaining a median **`17.26 ms` (~58 FPS)** at `1600×900` on Intel Arc 130V (`Forward Mobile + D3D12`).

---

## 🚀 Quick Start & Downloads

Casual players **do not need Godot, Git, or external runtimes**. Grab either Windows package from [**GitHub Releases (v28)**](https://github.com/sanhyen/XiaojuWorld/releases/tag/v28):

| Artifact | Target Audience | Highlights | Size |
| :--- | :--- | :--- | :--- |
| **`XiaojuWorld-v28-Setup.exe`** | **All Windows Players (Recommended)** | One-click bilingual wizard (English / 简体中文), installs without Admin rights under `%LOCALAPPDATA%\Programs\XiaojuWorld`, creates Desktop shortcut, clean uninstaller, full `v28` experience | `1,157.65 MiB` |
| **`XiaojuWorld-v28-Portable-win64.zip`** | Portable / Zero-Install Players | Extract and run `XiaojuWorld.exe` directly with `override.cfg` (`Forward Mobile + D3D12`, `1600×900`) and full `1,355.10 MiB` `XiaojuWorld.pck` | `1,364.84 MiB` |
| **`XiaojuWorld-v28-DevAssets.zip`** | Source Developers Only | Heavy binary assets kept outside Git (`terrain_field110.bin`, `assets/media/`, `.godot/` cache — 178 files), fetched & verified via `scripts/fetch_assets.ps1` | `947.19 MiB` |

> [!TIP]
> **Windows SmartScreen Notice & Integrity Check**
> - Because this is a non-commercial indie open-source release without a paid EV code-signing certificate, Windows Defender SmartScreen may display *"Windows protected your PC"*. Click **More info → Run anyway**, and verify checksums against [`SHA256SUMS.txt`](https://github.com/sanhyen/XiaojuWorld/releases/tag/v28):
>   ```powershell
>   Get-FileHash .\XiaojuWorld-v28-Setup.exe -Algorithm SHA256
>   ```

---

## 🗺️ Six Seamless World Sectors & 166 Landmarks

<table align="center">
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-station-shore.webp" alt="Seafront Station & Bay" width="100%">
      <br><b>① Seafront Station & Starsea Bay</b><br>
      <sub>B01 spawn glass dome, coastal avenue, Sea Wheel, and 202 m Observatory Tower</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-coral-island.webp" alt="Coral Island Resort" width="100%">
      <br><b>② Twin Resort Islands</b><br>
      <sub>Coral Island glass water villas, boardwalk loop, firefly forest trails, and boat docks</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-haien-park.webp" alt="Haien Fairytale Park" width="100%">
      <br><b>③ Haien Fairytale Theme Park</b><br>
      <sub>~200,000 m² walled peninsula, 118 m 6-floor Castle, Jellyfish Aquarium, and Planetarium</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-bazaar-v8.webp" alt="Cangming Ancient Bazaar V8" width="100%">
      <br><b>④ Cangming Ancient Bazaar V8</b><br>
      <sub>60 traditional shops across 8 guilds, 11 climbable interiors, and lantern pier shows</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-fairy-park.webp" alt="Fairy Nature Park" width="100%">
      <br><b>⑤ Cloud-Peak Fairy Nature Park</b><br>
      <sub>3-tier travertine pools & cascades, 1,015 flower/pine clusters, and coastal sea cliffs</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-sky-islands.webp" alt="Sky Islands Network" width="100%">
      <br><b>⑥ Sky Islands & 5 Ascent Routes</b><br>
      <sub>3 major floating islands + 12 cloud islets linked via swords, gliders, and sky whales</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>📋 Expand: World Sector Coordinates & 7 Curated Atlas Tours</b></summary>

| Sector | Highlights | Primary Traversal |
| :--- | :--- | :--- |
| **Mainland Bay & Town** | B01 arrival hall, B02–B06 themed showcases, 12 pocket parks, Ferris Wheel, 202 m Observatory | Walking (`WASD` + `Shift`), paved coastal roads |
| **Coral Island & Forest Island** | 16 waterfront walkways, 3 enterable glass villas, bridges to Haien | Footbridges & free-docking harbor boats (`E`/`F`) |
| **Haien Park (v15–v20)** | 5 auto-turnstile gates, 118 m Castle (6 floors incl. mirror maze & pipe organ), 7 rides, 15 NPCs | Grand avenue, 4-station monorail, south dock |
| **Cangming Bazaar V8 (v21–v28)** | 120,700 m² bay market, Wangchao 3F opera tavern, lantern workshop, 9 named NPCs, hand lanterns | West/south archways, mount gate, canal barges |
| **Cloud-Peak Fairy Park** | Pure landform design: upper/mid/lower travertine pools, 3 coastal headlands, 249 stepping stones | Twin sea bridges + `Shift` stair-climb assist |
| **Sky Islands Archipelago** | Floating palace courtyard + moon torii + 12 satellite reefs | 5 ascent mechanics triggered across the map (`E` / `Y`) |

</details>

---

## 🎮 Gameplay & Interactive Systems

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-atlas-map.webp" alt="Star Atlas Interactive World Map" width="100%">
      <br><b>Dual-Theme Star Atlas (<code>M</code>) & Field Guide (<code>G</code>)</b><br>
      <sub>Toggle hand-painted day/night charts, inspect all 166 landmarks & multi-floor blueprints, trace 3D golden A* waypoints, or fast-travel safely.</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-bazaar-story.webp" alt="Cangming Bazaar Story Dialogue" width="100%">
      <br><b>Cangming Guild Quests & Traditional Mini-Games</b><br>
      <sub>Follow six linked artisan tales, release lotus river lanterns, solve festive riddles, play pitch-pot, dine with NPCs, and sail cargo routes.</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/haien-fireworks-night.webp" alt="Haien Castle Fireworks" width="100%">
      <br><b>118 m Six-Floor Castle & Tricolor Fireworks</b><br>
      <sub>Explore crystal mirror mazes and tidal pipe organs, then cue custom multi-pattern fireworks from the castle deck or park plaza.</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-guide-ui.webp" alt="Gameplay Guide UI" width="100%">
      <br><b>Built-In Handbook (<code>G</code>) & Travel Journal (<code>J</code>)</b><br>
      <sub>Open quick-start cards anytime, snap clean <code>P</code>-mode viewfinder photos, and review stamps and keepsake letters in your journal.</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>⌨️ Expand: Complete Controls & Hotkey Map</b></summary>

| Key | Action |
| :--- | :--- |
| **`WASD` / Arrows** | Walk · Steer sword/glider · Pan 3D overhead camera & Star Atlas |
| **`Shift`** | Sprint (`18.45 m/s`) · Stair-climb assist · Glider dive boost |
| **`Space`** | Jump · Double-jump on Fairy Island · Photo shutter · Swim ascent |
| **`E` / `Y`** | Talk to NPCs · Board rides/boats (`E`/`F` disembark anywhere) · Activate sky ascents |
| **`M`** | Open the interactive Star Atlas map (day/night switch, marquee zoom, fast travel) |
| **`G`** | Toggle the Gameplay Guide handbook |
| **`J`** | Open the Travel Journal (stamps, photo lightbox album, letters, replays) |
| **`P`** | Clean viewfinder photo mode |
| **`V`** | 3D overhead camera / Ride first-third person toggle |
| **`H` / `Esc`** | `H` toggle quest tracker · `Esc` close dialog / exit flight |
| **`F6` / `B` / `Tab`** | `F6` cycle time & weather · `B` backpack & handhelds · `Tab` collection codex |

</details>

---

## ⚙️ Architecture & Verified Benchmarks

```mermaid
flowchart LR
    A["main.tscn → main.gd"] --> B["RenewalLayer.bootstrap_now()"]
    B --> C["Tier 0 Core (< 5.5s)"]
    B --> D["WorldSectorStreamer (Tier 1)"]
    C --> C1["B01 Spawn Region & Baked Road/River Caches"]
    C --> C2["UIStateManager + Star Atlas / Guide Metadata"]
    C --> C3["StreamCellDispatcher 4-Stage Pipeline"]
    D --> D1["Sequential ResourceLoader Threaded Preloads"]
    D --> D2["FrameBudget (1500 us/frame) Sliced Mounting"]
    D --> D3["Distant Sector Sleep + 55m LoadingCurtain"]
```

### Measured Benchmarks (Intel Arc 130V · `1600×900` · Forward Mobile + D3D12)

| Metric | `v23` Legacy Baseline | `Phase 3` (`v24`) | `v28` Open-Source Release | Improvement |
| :--- | ---: | ---: | ---: | :--- |
| **PCK Footprint** | `1,852.97 MiB` (`7,899` files, 162 `.gdc`) | `1,419.69 MiB` (`3,272` files) | **`1,355.10 MiB` (`2,873` files, `0 .gdc`)** | **-26.9% size · -63.6% files** |
| **Cold Startup** | `77.562 s` | `13.036 s` | **`5.156 s`** (`4.477 s` EXE smoke) | **~15× faster boot** |
| **Walk Frame Time** | `56.80 ms` avg (`17.6 FPS`) | `30.70 ms` avg · `14.44 ms` med | **`17.26 ms` median (~`58 FPS`)** | **Smooth iGPU roaming** |
| **Bazaar V8 Budget** | — | — | **`178` Draw Calls / `187,668` tris** | **60 shops · <=4 lights/bucket** |

See [**docs/BUILD.md**](docs/BUILD.md) for step-by-step instructions to fetch `DevAssets`, open in Godot `4.7.2-stable`, build `XiaojuWorld.pck`, and run `tools/audit_pck_guard.py`.

---

## 📜 Layered Licenses & Non-Commercial Disclaimer

This repository separates original source code from third-party art under clear layered terms (see [`LICENSE`](LICENSE) & [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)):

| Component | Path | License |
| :--- | :--- | :--- |
| **Original GDScript, Shaders, Build & QA Tools** | `project/scripts/`, `project/shaders/`, `tools/`, `scripts/` | [**MIT License**](LICENSE) |
| **Yuushya Townscape Textures & Prop Kit** | `project/assets/yuushya/`, `project/data/renewal/yuushya_props_kit_v10.res` | [**CC BY-NC-SA 4.0**](THIRD_PARTY_NOTICES.md) |
| **Noto Sans SC Font** | `project/assets/fonts/` | **SIL Open Font License 1.1** |
| **Procedural Seamless Textures & Ambient Audio** | `project/assets/bazaar/textures/`, `project/assets/audio/` | **CC0 1.0 Universal** |
| **Voxel Block Reference Textures** | `project/assets/minecraft_26_3/` | Original rights-holder terms; **strictly non-commercial fan usage only** |

> [!IMPORTANT]
> **Non-Commercial Fan-Work Disclaimer**: *XiaojuWorld* is a free, open-source, non-commercial fan exploration project and technical refactoring showcase. Commercial resale, paid redistribution, or commercial promotion is strictly prohibited. All personal `UserMedia/` and `userdata/` have been permanently removed from both source and release builds. Rights holders may contact us via GitHub Issues for prompt adjustment or removal of any disputed material.
