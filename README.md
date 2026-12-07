<div align="center">

<h1>🌊 小鞠世界 · 海风与星光（XiaojuWorld · 0170 皇家精工版）</h1>

<p>
  <b>零压力的碧海仙山、江南水上古坊市与浮空群岛——基于 Godot 4.7.2（Forward Mobile + D3D12）打造、100% 纯可读 GDScript（<code>0 .gdc</code>）驱动的治愈系开放世界探索乐园</b>
</p>

<p>
  <b>简体中文</b> | <a href="README.en.md">English</a>
</p>

<p>
  <a href="#-一键下载与开箱游玩">一键下载体验</a> ·
  <a href="#-六大无缝探索板块与-166-处星图地标">六大世界板块</a> ·
  <a href="#-核心玩法与交互体验">实景玩法</a> ·
  <a href="#-纯源码架构与实测性能演化">技术架构与基准</a> ·
  <a href="docs/BUILD.md">从源码构建</a>
</p>

<p>
  <img src="https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=flat-square&logo=godotengine&logoColor=white" alt="Godot 4.7.2">
  <img src="https://img.shields.io/badge/Renderer-Forward%20Mobile%20%2B%20D3D12-1B4965?style=flat-square" alt="D3D12 Forward Mobile">
  <img src="https://img.shields.io/badge/GDScript-154%20Scripts%20%C2%B7%200%20.gdc-2A9D8F?style=flat-square" alt="Pure GDScript">
  <img src="https://img.shields.io/badge/Release-v28%20(%E6%B2%A7%E6%BA%9F%E5%8F%A4%E5%9D%8A%E5%B8%82%20V8)-C9973B?style=flat-square" alt="Release v28">
  <img src="https://img.shields.io/badge/License-MIT%20%2B%20CC%20BY--NC--SA%204.0-5C6B73?style=flat-square" alt="License">
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-night.webp">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/hero-day.webp">
  <img src="docs/media/hero-day.webp" alt="小鞠世界实机 D3D12 全景：海风车站与 118 米海恩蔚蓝童话巨城" width="100%">
</picture>

<p><sub>▲ 实机 D3D12（1600×900 · 2x MSAA）渲染，随你的 GitHub 明/暗色外观自动切换晴昼海湾与星夜极光</sub></p>

</div>

---

## ✨ 动图实拍 · 跃入海风与云海

<table align="center">
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-sky-sword.webp" alt="御剑穿云" width="100%">
      <br><b>御剑穿云 · 五路登空</b><br>
      <sub>风环加速滑翔、水柱泉跃与花鲸摆渡，直抵百米浮空宫苑</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-bazaar-night.webp" alt="沧溟古坊市夜火" width="100%">
      <br><b>沧溟夜市 · 潮埠入夜</b><br>
      <sub>v28 古坊市 V8：60 栋江南水榭、主帆映波与孔明放灯大秀</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/demo-haien-coaster.webp" alt="海恩跨海过山车" width="100%">
      <br><b>海恩狂飙 · 极光海岸</b><br>
      <sub>20 万㎡主题游乐园跨海过山车，360° 自由环视星夜海湾</sub>
    </td>
  </tr>
</table>

---

## 🏮 为什么有这个开源项目？

《小鞠世界 · 海风与星光》（0170 皇家精工版）最初是一座包含早期未整理脚本与字节码资源的大型同人开放世界工程。在 `v25 → v28` 历时多轮的精工重构后，我们完成了三件事：

1. **100% 还原为纯可读 GDScript（`0 .gdc` / `0 .gd.remap`）**：彻底告别早期难以维护的黑盒字节码，将世界流式流加载、物理通行修复、NPC 剧情状态、星海罗盘、游乐设施与古坊市系统全部重铸为 **154 份明文 GDScript** 与 **232 份原生场景**，供爱好者直接学习与二次创作。
2. **全量保留原版世界内容与视听灵魂**：本次开源遵从「**世界体验一分不少，个人隐私一毫不泄**」的原则——安装包与源码中 **100% 保留全部 6 大板块、166 处星图地标、60 栋古坊市建筑、118 m 海恩巨城及全部 12 段 `.ogv` 原版内置视听素材**，零删减、零减面；仅彻底剔除作者本机私人媒体库（`UserMedia/`）与个人本机存档（`userdata/`）。
3. **从 `77.56 s` 到 `5.16 s` 的桌面核显体验跃迁**：通过 `WorldSectorStreamer` Tier 0 / Tier 1 分层切片与离线 `.scn`/`.res` 预洗，在 Intel Arc 130V 核显 `1600×900`（`Forward Mobile + D3D12`）实测下冷启耗时缩短近 **15 倍**，行走中位帧时稳定于 **`17.26 ms`（约 58 FPS）**。

---

## 🚀 一键下载与开箱游玩

普通玩家**无需安装 Godot、Git 或任何运行库**，前往 [**GitHub Releases (v28)**](https://github.com/sanhyen/XiaojuWorld/releases/tag/v28) 下载安装包或便携压缩包即可直接进入世界。

| 分发资产 | 适用人群 | 说明与特点 | 打包容量 |
| :--- | :--- | :--- | :--- |
| **`XiaojuWorld-v28-Setup.exe`** | **所有 Windows 玩家（推荐）** | 一键向导安装（中文 / English），免管理员权限安装至 `%LOCALAPPDATA%\Programs\XiaojuWorld`，自带桌面快捷方式、干净卸载与完整 `v28` 视听体验 | `1,157.65 MiB` |
| **`XiaojuWorld-v28-Portable-win64.zip`** | 绿色便携 / U 盘收藏玩家 | 解压后直接双击 `XiaojuWorld.exe` 即可游玩，内置官方完整 `v28` 主程序、PCK 与 D3D12 默认配置 | `1,364.84 MiB` |
| **`XiaojuWorld-v28-DevAssets.zip`** | 源码学习与二次构建开发者 | 仓库源码外的大体积二进制补充包（`terrain_field110.bin`、`assets/media/` 及部分导入缓存，共 178 文件），由 `scripts/fetch_assets.ps1` 自动下载校验 | `947.19 MiB` |

> [!TIP]
> **Windows SmartScreen 提示说明 & 完整性校验**
> - 本项目为免费非商业个人开源作品，发布包暂未购买商业代码签名证书。若 Windows 弹出「Windows 已保护你的电脑」提示，请点击 **「更多信息」 → 「仍要运行」**，或对照 Release 中的 [`SHA256SUMS.txt`](https://github.com/sanhyen/XiaojuWorld/releases/tag/v28) 使用 PowerShell 验证文件指纹：
>   ```powershell
>   Get-FileHash .\XiaojuWorld-v28-Setup.exe -Algorithm SHA256
>   ```
> - 初次启动若出现显卡驱动首次编译着色的轻微加载波动属于正常现象，程序默认以 **`Forward Mobile + D3D12 + 2x MSAA`（`1600×900`）** 运行。

---

## 🗺️ 六大无缝探索板块与 166 处星图地标

<table align="center">
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-station-shore.webp" alt="海风车站与海汐正湾" width="100%">
      <br><b>① 海风车站与海汐正湾</b><br>
      <sub>默认出生点 B01 穹顶钟楼、林荫直通大道与 202 m 星穹瞭望塔</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-coral-island.webp" alt="近海双岛度假区" width="100%">
      <br><b>② 近海双岛（珊瑚岛 & 萤火森屿）</b><br>
      <sub>碧海水上玻璃木屋、环形木栈道、码头泊舟与夜间萤火光径</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-haien-park.webp" alt="海恩院童话梦境乐园" width="100%">
      <br><b>③ 海恩院 · 蔚蓝童话梦境乐园</b><br>
      <sub>约 20 万㎡封闭主题巨园、118 m 六层城堡、室内水母馆与天象穹顶</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-bazaar-v8.webp" alt="沧溟元宵古坊市 V8" width="100%">
      <br><b>④ 沧溟元宵古坊市 V8（新旗舰）</b><br>
      <sub>60 栋八行当江南楼阁、11 栋可攀梯入室酒楼与主帆灯会码头</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-fairy-park.webp" alt="云岫仙山自然公园" width="100%">
      <br><b>⑤ 云岫仙山 · 仙泉叠池海岬</b><br>
      <sub>三级钙华跌水灵泉、千株松樱花海、玄武岩海蚀岬角与自然踏步环径</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/media/sector-sky-islands.webp" alt="天空群岛与五路登空" width="100%">
      <br><b>⑥ 天空群岛与五路登空网络</b><br>
      <sub>三座主浮空岛 + 十二云礁、浮空宫苑、御剑/滑翔/花鲸立体升空</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>📋 展开查看：六大板块坐标定位与 7 条《山海星图》主题漫游线</b></summary>

| 板块 / 系统 | 核心看点与实测规模 | 代表入口 / 交通方式 |
| :--- | :--- | :--- |
| **海风海湾 & 主岛城镇** | B01 站厅出发、B02~B06 主题场馆、12 处口袋公园、山海星轮摩天轮、202 m 星穹天海瞭望塔（6 层观景电梯） | `WASD` + `Shift`、海滨路网 |
| **近海双岛（珊瑚岛 / 萤火森屿）** | 16 条水岸栈桥网、3 栋可入透明玻璃水屋、跨海连桥通往海恩院 | 步桥 / 河海游船码头停靠 (`E/F`) |
| **海恩院童话乐园（v15–v20 精修）** | 5 座自动感应闸机入园、118 m 六层主城（2F 镜光迷宫、3F 潮汐管风琴）、7 大 `360°` 自由视角游乐项目、2 大纯室内馆、15 位 NPC | 迎宾直通大道、游园高空单轨、南湾游船码头 |
| **沧溟元宵古坊市 V8（v21–v28）** | 120,700 m² 水岸街区、60 栋八行当商铺、望潮酒楼 3 层水上戏台、放灯埠孔明灯秀、9 位具名 NPC（「六艺名宿」+ 三位执事）、8 款手提道具 | 西/南坊市牌坊、下马碑控车、内港水道渡舟 |
| **云岫仙山与自然叠池** | 纯自然零违和造景：3 级钙华上/中/下池溪流、3 处海岸海蚀岬角、1,015 簇花海与松樱、249 块自然青石踏步 | 跨海大桥 + 山腰栈道 + `Shift` 助推直登 |
| **天空群岛 & 五路登空** | 3 座核心浮岛 + 12 块浮空云礁，串联御剑穿云台、水柱泉跃、花鲸摆渡、滑翔热气流与云梯阶阵 | 地图全域分布 5 类升空入口（`E` / `Y` 触发） |
| **《山海星图》7 条导览漫游线** | 海风海湾漫步 · 云岫仙山登顶 · 五路登空环游 · 寻光实拍打卡 · 双岛度假慢游 · 海恩全园巡礼 · 沧溟古坊市夜游 | 游戏内按 `M` 随时点亮 3D 金色指引箭头 |

</details>

---

## 🎮 核心玩法与交互体验

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-atlas-map.webp" alt="山海星图交互界面" width="100%">
      <br><b><code>M</code> 键双主题交互「山海星图」& <code>G</code> 键导览手册</b><br>
      <sub>实时切换晴昼/星夜手绘海图，检索 166 处地标详情与建筑内部蓝图，一键生成地面 3D 金色寻路箭头或安全传送。</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-bazaar-story.webp" alt="沧溟六艺名宿对话" width="100%">
      <br><b>沧溟「六艺名宿」古风长卷叙事 & 市集雅戏</b><br>
      <sub>与沈渡、林汐等古风名宿展开六环解谜线，体验投壶、放荷花灯、猜灯谜、茶点品茗、点戏台宫商演奏与跨岛水路押运。</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/media/haien-fireworks-night.webp" alt="海恩巨城星夜烟花大秀" width="100%">
      <br><b>118 m 六层童话巨城 & 三色星夜焰火总控</b><br>
      <sub>自由穿梭城堡镜光迷宫与管风琴殿堂，在西正门与 5F 烟花总控台自由调色并点亮菊花、柳叶与星环烟花矩阵。</sub>
    </td>
    <td width="50%" valign="top">
      <img src="docs/media/gameplay-guide-ui.webp" alt="游戏内 G 键玩法导览手册" width="100%">
      <br><b>内置《世界玩法导览》与 <code>J</code> 键旅行手札相册</b><br>
      <sub>随时按 <code>G</code> 查看所在片区推荐玩法与全热键速查，按 <code>P</code> 呼出无 HUD 摄影取景框定格原图，并永久收入手札相册。</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>⌨️ 展开查看：完整键盘与鼠标操作按键表（与游戏内 [G] 手册完全一致）</b></summary>

| 按键 | 功能说明 |
| :--- | :--- |
| **`WASD` / 方向键** | 自由移动 · 御剑 / 滑翔转向 · 3D 全局俯视平移 · 地图缩放平移 |
| **`Shift`** | 加速奔跑（`18.45 m/s`） · 云岫仙山长阶登山助推 · 滑翔俯冲加速 |
| **`Space`** | 跳跃 · 仙山二段跳 · 拍照快门 · 游泳上浮 / 离开部分载具 |
| **`E` / `Y`** | 与 NPC 对话 · 登摩天轮 · 乘游船（`E/F` 随时靠岸/下船） · 激发御剑/天泉登空与打卡收录 |
| **`M`** | 打开全新「山海星图」全景大地图（昼夜双版、框选高倍放大、路线高亮与安全传送） |
| **`G`** | 打开 / 关闭《小鞠世界 · 玩法导览手册》 |
| **`J`** | 打开《海风星图手札》（主线星图印章 / 实拍相册灯箱 / 暖心回信 / 庆典回放） |
| **`P`** | 开启纯净摄影取景框（含 8 处打卡机位与全地图任意自由取景抓拍） |
| **`V`** | 切换 3D 实时全局俯视相机（右键拖拽 · 滚轮升降 · 左键直传） / 骑乘一三人称切换 |
| **`H` / `Esc`** | `H` 收起或展开右上角极简任务条 · `Esc` 退出当前弹窗 / 飞行 / 取景 |
| **`F6` / `B` / `Tab`** | `F6` 瞬切晴昼/暮色/星夜/细雨 · `B` 随身百宝匣与行囊 · `Tab` 收藏图鉴 · `O` 视角调整 |

</details>

---

## ⚙️ 纯源码架构与实测性能演化

### 核心冷启与流式调度链路（v25–v28 基线）

```mermaid
flowchart LR
    A["main.tscn → main.gd"] --> B["RenewalLayer.bootstrap_now()"]
    B --> C["Tier 0 启动底座 (< 5.5s)"]
    B --> D["WorldSectorStreamer (Tier 1)"]
    C --> C1["B01 出生点近景 & 离线路网/河道缓存"]
    C --> C2["UIStateManager + M 星图 / G 导览元数据"]
    C --> C3["StreamCellDispatcher 四阶段流式块管线"]
    D --> D1["单并发顺序 LoadThreadedRequest 预加载"]
    D --> D2["FrameBudget (1500 us/帧) 静默分片挂载"]
    D --> D3["远区板块自动休眠 / 55m 跨边 LoadingCurtain 兜底"]
```

### 实测版本性能对比（Intel Arc 130V · `1600×900` · Forward Mobile + D3D12）

| 核验指标 | `v23` 重构前基线 | `Phase 3` (`v24` 流式底座) | `v28` 现行开源终版 | 总体改善 |
| :--- | ---: | ---: | ---: | :--- |
| **PCK 包体与文件数** | `1,852.97 MiB`（`7,899` 含 162 `.gdc`） | `1,419.69 MiB`（`3,272` 文件） | **`1,355.10 MiB`（`2,873` 文件 / `0 .gdc`）** | **包体 -26.9% · 文件数 -63.6%** |
| **冷启可操作首帧** | `77.562 s` | `13.036 s` | **`5.156 s`**（EXE 冒烟 **`4.477 s`**） | **冷启提速 ~15×** |
| **行走中位 / 均值帧时** | 均值 `56.80 ms`（`17.6 FPS`） | 均值 `30.70 ms` · 中位 `14.44 ms` | **中位 `17.26 ms`（约 `58 FPS`）** | **核显畅游零长卡顿** |
| **古坊市峰值渲染负担** | — | — | **`178` Draw Calls / `187,668` 三角面** | **60 栋商铺 + 夜景灯光桶上限 ≤4** |

> 完整开发与重打包步骤（`scripts/fetch_assets.ps1` → `tools/build_pck.gd` → `tools/audit_pck_guard.py`）请参阅 [**docs/BUILD.md**](docs/BUILD.md)。

<details>
<summary><b>📁 展开查看：开源仓库目录与源码结构（2,928+ 纯源码文件，单文件均 &lt; 40 MiB）</b></summary>

```text
XiaojuWorld/
├── README.md / README.en.md          # 双语项目首页与实机多媒体说明
├── LICENSE / THIRD_PARTY_NOTICES.md  # MIT 源码协议与分级第三方资产授权清单
├── AGENTS.md                         # v25+ 纯源码架构与防臃肿发版工程宪法
├── docs/
│   ├── BUILD.md                      # 完整源码构建、资源补全与 PCK 门禁教程
│   └── media/                        # 16:9 实机截图、3 组动态 WebP 与 Social Preview
├── scripts/
│   ├── fetch_assets.ps1              # 自动下载并 SHA-256 校验补全 DevAssets 二进制包
│   └── check_oss_hygiene.py          # Git 提交前零隐私、零 .gdc 与零超大文件门禁检查
├── installer/
│   ├── XiaojuWorld.iss               # Inno Setup 6.7+ 一键安装包脚本（双语 / 免提权）
│   ├── override.cfg                  # D3D12 + Forward Mobile + 1600x900 默认参数覆盖
│   └── NOTICE.txt                    # 安装向导展示的非商业同人许可声明
├── project/                          # Godot 4.7.2 唯一运行时源码与资源根目录
│   ├── scripts/                      # 154 份全可读 GDScript（renewal/ 架构、古坊市、海恩院、仙山、天域）
│   ├── shaders/                      # 地形、海面、水面与天空群岛着色器
│   ├── scenes/                       # 入口 main.tscn 及世界场景文件
│   ├── data/                         # 星图 JSON/资源契约、对话手札数据与离线烘焙缓存
│   └── assets/                       # 模型、材质、Yuushya 街景包（CC BY-NC-SA 4.0）与开源字体
└── tools/                            # PCK 纯源码打包器（build_pck.gd）、门禁审计（audit_pck_guard.py）与离线烘焙工具
```

</details>

---

## 📜 开源协议与非商业同人免责声明

本项目遵循「**代码、工具与美术资产分层授权**」原则，所有组件权利清晰可查（详见 [`LICENSE`](LICENSE) 与 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)）：

| 资产类别 | 仓库路径 | 适用许可协议 |
| :--- | :--- | :--- |
| **自研 GDScript 脚本、着色器、工程工具、文档** | `project/scripts/`、`project/shaders/`、`tools/`、`scripts/` | [**MIT License**](LICENSE) |
| **Yuushya Townscape 建筑纹理与街景小品套件** | `project/assets/yuushya/`、`project/data/renewal/yuushya_props_kit_v10.res` | [**CC BY-NC-SA 4.0**](THIRD_PARTY_NOTICES.md)（署名-非商业性使用-相同方式共享） |
| **思源黑体（Noto Sans SC）字体** | `project/assets/fonts/` | **SIL Open Font License 1.1** |
| **程序化生成无缝砖木贴图与环境合成音效** | `project/assets/bazaar/textures/`、`project/assets/audio/` | **CC0 1.0 Universal** |
| **体素方块参考贴图** | `project/assets/minecraft_26_3/` | 依据原权利方条款，**仅限非商业同人学习与演示用途** |

> [!IMPORTANT]
> **非官方同人非商用免责声明**：《小鞠世界 · 海风与星光》为免费、开源、非商业性质的同人开放世界探索乐园与引擎工程学习项目，**严禁任何形式的商业售卖、付费打包分发或商业引流**。本开源仓库及全部 Release 分发包已完整移除个人媒体文件夹（`UserMedia/`）与本机存档目录（`userdata/`）。如原权利人认为部分视听素材或同人展示内容存在任何不当之处，欢迎通过 GitHub Issue 联系，我们将在第一时间配合调整或移除。
