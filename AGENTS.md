# 《小鞠世界（0170 皇家精工版）》工作区工程规范（AGENTS.md）

本文件为 `D:\xiaojuWorld` 的强制工程宪法，适用于所有新增景点、玩法、美术重构、性能优化与发版任务。目标：**持续新增世界内容的同时，守住 v25 纯源码无 `.gdc` 底座的整洁度、冷启速度与包体秩序，严防再次臃肿。**

---

## 一、现行架构基线（v25 起）

- **引擎与渲染**：`Godot 4.7.2-stable`、`Forward Mobile + D3D12`、`2x MSAA` 默认（保留 `--msaa`/`--fxaa`/`--vsync` 开关）、`far=4000`、`cull_disabled` 零黑斑基线。**禁止擅自切换 `Forward+`。**
- **代码底座**：`100%` 可读原生 GDScript（`0` `.gdc`、`0` `.gd.remap`），入口为明文 `renewal/project/scenes/world/main.tscn` → `main.gd` → `RenewalLayer.bootstrap_now()`。
- **默认出生点**：海风车站 `(289.0, 6.0, 248.0)`（`Cell_3_2`）。
- **核心目录职责**：
  - `renewal/project/`：唯一运行时源码与资源根目录（严禁堆放临时实验/QA 探针）。
  - `renewal/tools/`：打包器 `build_pck.gd`、离线烘焙脚本、门禁脚本 `audit_pck_guard.py`。
  - `renewal/work/`：临时基准、审计、试验 PCK 与隔离 profile（交付前清理大文件）。
  - `renewal/dist/皇家精工全图0170/`：正式运行目录（主程序 `XiaojuWorld.exe`、`XiaojuWorld.pck`、`userdata/`、`UserMedia/`）。
  - `renewal/backups/`：历史正式包与源码快照（**只增不删、绝不修改**）。

---

## 二、防臃肿六条硬铁律

1. **Tier 0 / Tier 1 严格分层（防冷启回退）**
   - 所有新增景点、建筑群、NPC 剧情、游乐设施、装饰与玩法模块，**默认一律注册为 Tier 1 扇区**（通过 `WorldSectorStreamer.register_sector()` 接入，按玩家距离、快捷键同步触发或空闲帧预算挂载）。
   - **严禁**将出生点 `300 m` 之外的重型网格构建、大贴图/大 `.res` 同步加载或全图遍历塞入 Tier 0 启动链。
   - 新增 Tier 1 预加载资源统一登记在 `world_sector_streamer.gd` 的 `TIER1_PRELOAD_PATHS`，并保持在出生点稳定（`_spawn_settled`）后按单路顺序异步预读，禁止同时并发大量 `load_threaded_request()` 抢占 PCK 锁。

2. **离线预洗与紧凑缓存优先（防运行期双倍开销）**
   - 静态场景裁剪、拆除、重刷材质、地形遮罩、碰撞体优先离线烘焙到 `assets/world_clean/` 或 `data/renewal/` 的原生 `.scn` / `.res` 缓存。
   - **严禁**在启动期写“原版先造、补丁再藏/再删/再重刷”的补丁链，禁止启动期做逐三角形 CPU 光栅化或十万级字典遍历。
   - 若离线缓存已替代原始 `.glb` / 整包 `.res` / 原始流式 `.scn`，**必须同步在 `renewal/tools/build_pck.gd` 中排除被取代旧文件**，防止新旧资产重复入包导致体积膨胀。

3. **零 `.gdc` 与零 QA 污染（防目录腐化）**
   - 正式包内永久保持 **`gdc == 0`、`gd_remap == 0`**。
   - `main.gd` 与 `world.gd` 严禁 `preload()` 非启动必需脚本、烘焙脚本或 QA 脚本。
   - QA/验收/探针脚本一律放 `renewal/project/scripts/renewal/qa/`（打包时自动剥离至 `qa_overlay.pck`）或 `renewal/work/`，禁止漏进正式 `XiaojuWorld.pck`。

4. **内容、体验与存档不可破坏边界**
   - `XiaojuWorld.exe`、`userdata/`、`UserMedia/`、`renewal/backups/` 历史文件 **0 改动**。
   - 现有全部场景建筑、景点、NPC、游乐设施与 `12` 段 `.ogv` 视频 **100% 保留、零减面、零删减**。
   - 现有操作按键（`WASD`/`Shift`/`Space`/`E`/`F`/`M`/`V`/`G`/`Y`/`R`/`X`/`1~6`/`Esc`/鼠标与 360° 视角）与手感不变；**不新增用户未要求的可见 UI**。
   - 老玩家存档 `user://save/precision_v1/progress.json`（SHA-256 信封 + 35 项已核验键值 + 未知键透传）及 `progress.bak` 损坏回退 **100% 无损兼容**。

5. **发版量化门禁（不达标禁止覆盖 `dist\`）**
   - **包体与洁净门禁**：运行 `python D:\xiaojuWorld\renewal\tools\audit_pck_guard.py <out.pck>` 必须返回退出码 `0`（`gdc=0`、`gd_remap=0`、`ogv=12`、无 QA 泄漏、无新旧重复资产）。
   - **性能门禁（Intel Arc 130V, `1600×900`, Forward Mobile + D3D12）**：
     - `bench_walk.gd` 冷启 **`<= 6.0 s`**（超 `5.5 s` 必须排查 Tier 0 增量）；
     - 行走均值帧时 **`<= 30.0 ms`**；
     - 全流程 **`0` 脚本报错、`0` 渲染报错**。
   - **功能门禁**：在隔离 profile 下跑通 `verify_v14`、`verify_atlas`、`islandwalk`、`verify_saves_and_media`、`test_save_spawn` 及受影响模块专项 QA，全部 `EXIT=0, ERRS=0`。

6. **安全发布与收尾清理**
   - 覆盖 `dist\` 正式包前，必须先将旧版 `XiaojuWorld.pck` 备份至 `renewal/backups/pre_<ver>_<date>/`。
   - 同步发布至 `renewal/dist/皇家精工全图0170/XiaojuWorld.pck` 与 `renewal/dist/XiaojuWorld.pck`，核对双路径 SHA-256 一致，并做一次正式 `XiaojuWorld.exe` 隔离冷启冒烟。
   - 顶部追加 `LATEST_BUILD.txt`；清理 `renewal/work/` 下临时隔离 profile 与大体积中间 `.pck`；确认 `ACTIVE_PROCS=0`（无残留 Godot/XiaojuWorld 进程）。

---

## 三、开发操作手册与规则演进纪律

- **详细开发、烘焙、隔离测试与发版命令**：按需读取工作区技能 `.agents/skills/xiaoju-world-dev/SKILL.md`。
- **使用 `/learn` 沉淀新经验时的分工**：
  - 影响全局的硬边界、红线或门禁 → 精炼补充到本文件 `AGENTS.md`（保持总长 `< 8 KB`，远离 `24 KB` 上限）。
  - 具体模块的开发套路、踩坑细则、命令模板 → 写入 `.agents/skills/xiaoju-world-dev/SKILL.md` 或其 `references/`，按需加载、不占常驻上下文。
