# ✨ 特效外挂字幕观看指南（VSFilterMod）

本仓库部分 Live 字幕（尤其是渐变色歌词特效）依赖 **VSFilterMod** 插件渲染。以下教程整理自个人日常方案，特别感谢同僚 **WeissP** 的悉心指导。

---

## 方法一（推荐）：一键独立启动脚本（零污染）

如果你平时用 PotPlayer 看番、已经调好了自己的滤镜或渲染器（如 madVR / XySubFilter），不希望为了看 Live 永久改动日常播放器的设置，推荐使用本目录提供的一键启动脚本：

- [`Live特效字幕启动器.bat`](Live%E7%89%B9%E6%95%88%E5%AD%97%E5%B9%95%E5%90%AF%E5%8A%A8%E5%99%A8.bat)
- [`live_launcher.ps1`](live_launcher.ps1)

### 脚本会自动帮你做什么？
1. **自动检测 PotPlayer**：自动识别本机 64 位 / 32 位 PotPlayer 安装位置。
2. **一次性部署并注册插件**：检查是否已注册 `VSFilterMod.dll`；若未找到，将优先读取同目录下的 `VSFilterMod.dll`，或自动从 GitHub Release 下载并静默注册（仅首次需要管理员授权）。
3. **独立配置隔离（用完即还原）**：启动前先备份你原有的 PotPlayer 滤镜与内置字幕设置，临时启用 `VSFilterMod` 并关闭 PotPlayer 内置字幕；**当你关闭 PotPlayer 后，脚本会自动把配置完整还原回原样**。
4. **支持拖拽播放与批量装字体**：
   - 直接**双击** `Live特效字幕启动器.bat` 启动隔离模式下的 PotPlayer。
   - 将 **Live 视频文件** 直接拖到 `.bat` 图标上，即可直接用隔离模式播放。
   - 将 **字体文件夹**（或选中的 `.ttf` / `.otf` / `.ttc` 字体文件）拖到 `.bat` 图标上，可一键免管理员批量安装到当前用户的 Windows 字体库。

> [!TIP]
> 如果因为电脑意外断电或强制结束进程导致未能自动还原配置，再次运行脚本时会自动检测并恢复上次备份；也可在 PowerShell 中执行 `.\live_launcher.ps1 -RestoreOnly` 手动还原。

---

## 方法二：手动长期挂载配置（传统方案）

如果你希望长期、永久开启 `VSFilterMod`，或者希望手动了解每一步的原理，可按以下完整流程配置：

### 1. 准备软件与插件

1. **安装播放器**：下载并安装 **[PotPlayer](https://potplayer.daum.net/)**（或使用原分享网盘备份：[百度网盘](https://pan.baidu.com/s/1gf1XQLl)）。
2. **下载特效插件**：前往 GitHub Release 下载对应系统位数（32 位 / 64 位）的 **[VSFilterMod (r5.2)](https://github.com/hoshinohikari/VSFilterMod/releases/tag/r5.2)**，解压后将 `VSFilterMod.dll` 放入 **PotPlayer 的安装目录** 中。
3. **注册插件**：
   - 将 **[注册脚本](https://pan.baidu.com/s/1dFhdmQ9)** 放入 PotPlayer 安装目录，右键 **「以管理员身份运行」**。
   - **手动命令行方式**：若不想下载注册脚本，可打开管理员权限的命令行（CMD / PowerShell），切换到 PotPlayer 安装目录后执行：
     ```cmd
     regsvr32.exe VSFilterMod.dll
     ```

### 2. 在 PotPlayer 中挂载外部滤镜

1. 打开 PotPlayer，进入 **选项（F5） → 滤镜 → 全局滤镜优先权 → 添加外部滤镜**（如下图所示）：

   ![添加外部滤镜](add_external.png)

2. 选中 PotPlayer 安装目录中的 **`VSFilterMod.dll`** 并确定，列表中会出现两个滤镜选项。
3. 依次选中左侧列表中的这两个选项（下图 **蓝框**），在右侧均选择 **「强制使用」**（下图 **红框**），并使用 **「上移」** 按钮将 `(auto-loading version)` 版本移动到最顶部。
   > **注意**：如果列表中有其他外部滤镜，务必保证这两个 `VSFilterMod` 滤镜位于**最顶部**。

   ![调整滤镜优先级](change_priority.png)

### 3. 关闭 PotPlayer 内置字幕（防止双字幕重叠）

切换到左侧 **字幕** 选项页，取消勾选 PotPlayer 自带的字幕显示功能（下图红框处），否则内置字幕与 `VSFilterMod` 会同时渲染导致画面重叠：

![关闭内置字幕](pot_subtitle_option.png)

点击 **应用 / 确定** 保存设置。

### 4. 验证与加载字幕

- 打开 Live 视频播放时，如果右下角任务栏通知区域出现如下 **绿色小箭头（DirectVobSub）** 图标，即代表特效插件配置成功：

  ![任务栏小箭头图标](vobsub_icon.png)

- **自动加载**：将 `.ass` 字幕文件重命名为与视频文件**完全相同的名称**（仅保留各自扩展名），并放在同一目录下，播放时会自动挂载。
- **手动加载**：若未自动加载，可双击任务栏绿色小箭头（若无反应，可在播放画面上 **右键 → 滤镜 → DirectVobSub → 属性(滤镜)...**），在弹出的设置框中点击 **Open...** 手动选择字幕文件并点击 **应用 / 确定**：

  ![DirectVobSub 手动加载字幕](vobsub.png)

---

## 常见问题排查（FAQ）

- **画面同时出现两套字幕怎么办？**
  说明 PotPlayer 内置字幕未关闭。在播放画面按 `Alt + H` 或进入 **选项（F5）→ 字幕** 取消勾选「显示字幕」即可。
- **歌词渐变色没出来，或者字体变成默认宋体/黑体？**
  1. 确认已安装仓库 [`字体`](../字体) 目录内对应场次的字体文件（安装后需重启 PotPlayer）。
  2. 确认任务栏右下角出现了绿色小箭头图标，即确实由 `VSFilterMod` 接管渲染，而非 PotPlayer 内置字幕。
- **使用一键脚本时提示关闭 PotPlayer？**
  PotPlayer 在退出时会把内存中的设置写回注册表/配置文件，因此必须在无 PotPlayer 进程运行的前提下才能安全完成临时配置切换与还原。
