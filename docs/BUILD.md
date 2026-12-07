# 从源码构建与复现指南（Build from Source）

本文档说明如何从 `XiaojuWorld-OSS` 源码仓库还原完整的 `v28` 资源并重新构建可运行的 `XiaojuWorld.pck`。

> 如果你只是想**直接游玩**，无需从源码构建，请前往 [Releases](https://github.com/sanhyen/XiaojuWorld/releases) 下载 `XiaojuWorld-v28-Setup.exe` 或 `XiaojuWorld-v28-Portable-win64.zip`。

---

## 1. 环境准备

| 依赖 | 版本要求 | 说明 |
| :--- | :--- | :--- |
| 操作系统 | Windows 10 / 11 (x64) | 推荐支持 Direct3D 12 的显卡驱动 |
| Godot Engine | **4.7.2-stable** (`win64` 控制台版) | 渲染基线为 `Forward Mobile + D3D12` |
| Python | 3.10+ | 运行包体门禁与仓库洁净校验脚本 |
| PowerShell | Windows PowerShell 5.1 / PowerShell 7+ | 运行资源补全脚本 `scripts/fetch_assets.ps1` |
| Inno Setup *(可选)* | 6.7+ (`ISCC.exe`) | 仅重新编译 Windows 安装包 `Setup.exe` 时需要 |

---

## 2. 获取仓库与补全大型二进制资源

为了绕开 Git 单文件 100 MiB / Git LFS 配额限制，超过 Git 阈值或与原引擎强绑定的大型二进制资源（地形二进制 `terrain_field110.bin`、视听展示媒体 `assets/media/` 及部分 `.godot/` 导入缓存，共 178 个文件，约 `947.19 MiB`）托管于 Release 资产 `XiaojuWorld-v28-DevAssets.zip`。

```powershell
# 1. 克隆开源仓库
git clone https://github.com/sanhyen/XiaojuWorld.git
cd XiaojuWorld

# 2. 自动下载、校验 SHA-256 并解压全量 v28 资源（约 947 MiB）
powershell -ExecutionPolicy Bypass -File .\scripts\fetch_assets.ps1
```

如果已手动下载 `XiaojuWorld-v28-DevAssets.zip` 到本地，可直接指定 `-Archive` 参数离线校验解压：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\fetch_assets.ps1 -Archive "D:\Downloads\XiaojuWorld-v28-DevAssets.zip"
```

---

## 3. 在 Godot 4.7.2 中运行与调试

### 3.1 直接启动工程（用于开发调试）

```powershell
# 首次打开可先无头导入确认资源引用完整
& "D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --headless --path .\project --editor --quit

# 启动游戏预览（Forward Mobile + D3D12 + 2x MSAA）
& "D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --path .\project --rendering-method mobile --rendering-driver d3d12 --resolution 1600x900
```

> 若在无渲染界面的自动化环境中运行，可追加 `--audio-driver Dummy --offscreen`。

---

## 4. 构建 `XiaojuWorld.pck` 与执行门禁校验

仓库保留了纯源码 `0 .gdc` 打包器 `tools/build_pck.gd` 与门禁工具 `tools/audit_pck_guard.py`：

```powershell
mkdir -Force .\dist | Out-Null

# 1. 构建纯 GDScript 主包（自动排除 QA 探针与被离线缓存替代的旧资源）
& "D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" `
  --headless --path .\project --script ..\tools\build_pck.gd -- `
  .\project .\dist\XiaojuWorld.pck `
  --qa-overlay=.\dist\qa_overlay.pck `
  "res://project.binary=.\project\_project.binary.bak"

# 2. 执行包体洁净与完整性门禁（要求 EXIT=0：gdc=0, gd_remap=0, ogv=12）
python .\tools\audit_pck_guard.py .\dist\XiaojuWorld.pck
```

### 预期门禁基线（`v28`）

- `gdc = 0`（无编译字节码残留）
- `gd_remap = 0`
- `ogv = 12`（完整保留原版 12 段内置视听素材）
- 无 `qa/`、`userdata/`、`UserMedia/` 泄漏

---

## 5. 运行独立启动包与重新构建安装器（可选）

1. 将官方同版本的 **Godot 4.7.2-stable Windows 导出版主程序**（或原发布包中的 `XiaojuWorld.exe`）连同 `installer\override.cfg`、`installer\NOTICE.txt` 与新生成的 `.\dist\XiaojuWorld.pck` 放入同一目录即可直接运行。
2. 在**向 Git 提交变更前**，请先执行仓库洁净自检，确保未把 `DevAssets` 大文件、`UserMedia/`、`userdata/` 或 `.pck`/`.exe` 误提交到 Git：

```powershell
python .\scripts\check_oss_hygiene.py
```

3. 若需重新生成 Windows 安装包（需根据本机 `dist` 目录调整 `installer\XiaojuWorld.iss` 中的 `#define DistSourceDir`）：

```powershell
ISCC.exe .\installer\XiaojuWorld.iss
```
