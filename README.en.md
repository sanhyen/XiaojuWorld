<div align="center">

<h1>🌊 XiaojuWorld · Sea Breeze & Starlight (0170 Royal Edition · v28)</h1>

<p>
  <b>Play Out-of-the-Box on Windows — No Godot Editor or Dev Environment Required</b><br>
  <sub>Twin Resort Islands · 200,000 m² Coastal Theme Park · Waterfront Ancient Bazaar · Fairy Mountain & Sky Archipelago · 100% Readable GDScript (<code>0 .gdc</code>)</sub>
</p>

<p>
  <a href="README.md">简体中文</a> | <b>English</b>
</p>

<p>
  <a href="#-no-godot-needed-quick-start--downloads"><b>🎮 Download & Play</b></a> ·
  <a href="#-six-seamless-world-sectors--166-landmarks">🗺️ World Panorama</a> ·
  <a href="#-complete-gameplay--systems-guide">🎯 Full Gameplay Guide</a> ·
  <a href="#-controls--hotkeys">⌨️ Controls</a> ·
  <a href="#-architecture--verified-benchmarks">⚙️ Architecture & Benchmarks</a> ·
  <a href="docs/BUILD.md">🛠️ Build from Source</a>
</p>

<p>
  <img src="https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=flat-square&logo=godotengine&logoColor=white" alt="Godot 4.7.2">
  <img src="https://img.shields.io/badge/No%20Godot%20Needed-Direct%20Play%20(Win10%2F11)-2A9D8F?style=flat-square" alt="No Godot Needed">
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

## 🎮 No Godot Needed: Download & Play Directly!

> [!IMPORTANT]
> **Do you need Godot, Git, Python, or C++ runtimes installed to play? NO!**
>
> * **❌ Do NOT download via the green `<> Code → Download ZIP` button** if you just want to play — that archive only contains source code without the game executable.
> * **✅ Download from `Releases` on the right (or the direct links below)**: both the Installer and Portable `.zip` bundle the self-contained **Godot 4.7.2 Windows runtime + full 3D world + all 12 built-in `.ogv` audiovisual showcases** with zero external DLL dependencies (`Windows 10/11 x64` with DirectX 12).

| Package | Audience | Experience | Download |
| :--- | :--- | :--- | :--- |
| **💿 Windows One-Click Installer** | **All Players (Recommended)** | Bilingual wizard (简体中文 / English), no Admin required (`%LOCALAPPDATA%\Programs\XiaojuWorld`), Desktop shortcut, clean uninstaller, full `v28` world | `1,157.65 MiB`<br>[**Download Setup.exe**](https://github.com/sanhyen/XiaojuWorld/releases/download/v28/XiaojuWorld-v28-Setup.exe) |
| **📦 Portable Win64 Archive** | Zero-Install / USB Players | Extract anywhere and double-click **`XiaojuWorld.exe`** to play (`override.cfg` auto-locks `Forward Mobile + D3D12`, `1600×900`) | `1,364.84 MiB`<br>[**Download Portable.zip**](https://github.com/sanhyen/XiaojuWorld/releases/download/v28/XiaojuWorld-v28-Portable-win64.zip) |
| **🛠️ Developer Asset Pack** | Source Modders Only | Heavy binaries outside Git (`terrain_field110.bin`, `assets/media/`, `.godot/`, 178 files), fetched automatically by `scripts/fetch_assets.ps1` | `947.19 MiB`<br>[**View Release v28**](https://github.com/sanhyen/XiaojuWorld/releases/tag/v28) |

> [!TIP]
> **Windows SmartScreen Note & Integrity Verification**
> * Because this open-source release is unsigned, Windows Defender SmartScreen may display *"Windows protected your PC"*. Click **More info → Run anyway** and verify against [`SHA256SUMS.txt`](https://github.com/sanhyen/XiaojuWorld/releases/download/v28/SHA256SUMS.txt):
>   ```powershell
>   Get-FileHash .\XiaojuWorld-v28-Setup.exe -Algorithm SHA256
>   # Expected: 7DE0C3ACF0F5F85D9942ED212951CB7673F8612592984F3858F20D2756DC22DC
>   ```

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

---

## 🎯 Complete Gameplay & Systems Guide

### 1. Interactive UI Suite: Star Atlas (`M`), Field Guide (`G`), & Travel Journal (`J`)

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-atlas-map.webp" alt="Star Atlas Interactive World Map" width="100%">
      <br><b>Dual-Theme Star Atlas (<code>M</code>) & Multi-Floor Blueprints</b><br>
      <sub>Switch day/night charts, marquee-zoom up to 14×, inspect 166 landmarks and multi-story building layouts (6F Haien Castle, 202m Observatory, Fairy Palace), trace 3D golden A* waypoints, or fast-travel safely.</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-guide-ui.webp" alt="Gameplay Guide UI" width="100%">
      <br><b>Region-Aware Field Guide (<code>G</code>) & Live Recommendations</b><br>
      <sub>Detects your current region to highlight nearby activities across 6 tabs (Quick Start, Four Zones, Land/Sea Rides, 5 Sky Ascents, Storyline, Photo Journal), switchable via keys <code>1–6</code>.</sub>
    </td>
  </tr>
</table>

### 2. Cozy Storyline, Dynamic Companions, & Viewfinder Photography (`P`)

* **6 Dynamic Bay Companions**: Stationmaster **Lin Xi**, Stargazer **A Zhe**, Forest Keeper **Su He**, Architect **Hai Yin**, Mountain Apprentice **Qing Lan**, and Sky Pilot **Xing Yao** respond uniquely to the current weather (`sunny`, `sunset`, `night`, `rain`) AND how you arrived (`walk`, `bike`, `scooter`, `boat`, or which of the 5 sky ascents you took).
* **5 Zero-Pressure Story Chapters & 5 Relaxed Postcard Deliveries**: No timers, no fail states — collect 3 star prisms at the Ferris Wheel, explore firefly woods, unlock 3 seals on Fairy Mountain, and trigger the Moon Island meteor & fireworks celebration while receiving illustrated reply postcards in your `J` Journal.
* **Viewfinder Camera (`P`) & Lightbox Photo Album (`J`)**: Frame shots at 4 main story spots + **4 hidden camera spots** (Seafront Station, Firefly Observatory Cabin, Sea-Mirror Torii Gate, Whale-Summoning Bell Cliff), or snap free-roam landscapes saved as `.png` inside your permanent Journal album.

### 3. Cangming Ancient Bazaar V8 & Haien Coastal Theme Park

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-bazaar-story.webp" alt="Cangming Bazaar Story Dialogue" width="100%">
      <br><b>Cangming Guild Quests, Nine NPCs & Traditional Night Fair</b><br>
      <sub>Climb physical staircases inside 11 multi-floor waterfront halls (3F Wangchao Opera Tavern, Food Hall, Lantern Workshop, Bamboo Teahouse), solve 8 lantern riddles, play pitch-pot, launch lotus/sky lanterns, equip 6 handheld props (<code>X</code>), sail 4 cargo routes, and play pentatonic iron-flower shows.</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/sector-star-wheel.webp" alt="Shanhai Star Wheel and Sunset Bay" width="100%">
      <br><b>80 m Shanhai Star Wheel, 12 Boat Docks & Coastal Roaming</b><br>
      <sub>Ride the 24-cabin Ferris Wheel, steer 12 harbor boats with free anchoring/swimming anywhere (<code>E/F</code>), explore 17 craft workshops & 12 `.ogv` exhibition halls, or climb the 202 m Observatory Tower to its 180 m glass lighthouse deck.</sub>
    </td>
  </tr>
</table>

<img src="docs/media/haien-fireworks-night.webp" alt="Haien Castle Fireworks" width="100%">

* **Haien Park Highlights**: 5 automated ticket gates (10 passport stamps), **118 m 6-floor Castle** (1F quest hub & coaster waterfall tunnel, 2F mirror maze & monorail hub, 3F 11-pipe organ & shell chimes, 4F sky tea garden, 5F tricolor fireworks console, 6F 118 m overlook), **7 unrestricted 360° rides** (1150 m over-sea coaster, flume, 4-station monorail, glass carousel, pirate ship, sky swing, drop tower), plus **34 m Crystal Aquarium Tunnel**, **Dome Planetarium**, and 2F glass-wall **Sea Lounge**.

---

## ⌨️ Controls & Hotkeys

<details open>
<summary><b>⌨️ Complete Keyboard & Mouse Controls</b></summary>

| Key | Action |
| :--- | :--- |
| **`WASD` / Arrows** | Walk · Steer sword/glider · Pan 3D overhead camera & Star Atlas |
| **`Shift`** | Sprint (`18.45 m/s`) · Stair-climb assist · Glider dive boost |
| **`Space`** | Jump · Double-jump on Fairy Island · Photo shutter · Swim ascent |
| **`E` / `Y`** | Talk to NPCs · Board rides/boats (`E`/`F` dock or disembark anywhere) · Activate sky ascents |
| **`M`** | Open interactive Star Atlas map (day/night switch, marquee zoom, building blueprints, fast travel) |
| **`G`** | Toggle the Gameplay Guide handbook |
| **`J`** | Open the Travel Journal (stamps, photo lightbox album, letters, replays) |
| **`P`** | Clean viewfinder photo mode |
| **`V` / `O` / `R`** | `V` 3D overhead camera / Ride 1st–3rd person · `O` follow isometric view · `R` recenter |
| **`F6` / `B` / `Tab` / `X`** | `F6` cycle weather/time · `B` backpack & craft · `Tab` collection · `X` toggle handheld / boat seat |
| **`H` / `F` / `Esc`** | `H` toggle quest tracker · `F` dock or unstuck rescue · `Esc` close dialog / exit flight |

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

See [**docs/BUILD.md**](docs/BUILD.md) for instructions to fetch `DevAssets`, open in Godot `4.7.2-stable`, build `XiaojuWorld.pck`, and run `tools/audit_pck_guard.py`.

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
