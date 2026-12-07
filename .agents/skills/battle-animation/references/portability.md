# 使用、迁移与来源

## 调用

在项目中使用 Codex，输入：

> 使用 $battle-animation，为这把武器设计普攻与会心，先给实际站位的分镜和节奏表。

入口按任务读取四个子 skill。也可单独使用 $sprite-animation、$fx-craft、$animators-survival-kit、$action-choreography-reference。

## 换电脑

完整复制或通过 Git 同步项目里的 .agents/skills/，包括各目录的 SKILL.md、references、scripts、agents 和许可文件。这里都是普通文件，不依赖符号链接、另一台电脑的用户目录、全局 skill 安装或插件缓存。路径以 skill 文件或项目根目录为基准；项目可改盘符、改位置。

在新电脑用支持项目级 skills 的 Codex 打开这个项目。需要时新开聊天或刷新/重启客户端以重新发现 skill。仅阅读和调用这套设计说明不需要 Python 包。Git 同步时需将整个 .agents/skills/ 一并提交；文件存在本地不等于已经提交。

这套文件是开发助手的技能资料，不是 Godot 编辑器插件，也不是导出游戏运行时的依赖。

## 可选录制与测量脚本

fx-craft/scripts/capture.py 与 measure.py 原样保留。使用前先查看脚本帮助，检查当前机器的工具：
- Python 3.10 或更新版本、NumPy、Pillow。
- 对应版本的 Godot，以及 ffmpeg/ffprobe（测量和媒体处理时）。
- capture.py 的 perf 子命令额外调用 pgrep；原脚本此处面向 Unix 环境。Windows 上先复用项目已有性能测量方式，或在实际需要该子命令时适配进程检测，不能把缺少 pgrep 当作游戏性能问题。

从项目根目录运行录制脚本时显式传 --project .；--godot 指向本机可执行程序，--size 取当前实际窗口尺寸。不要把上游 game/、1920x1080 或作者示例中的 /tmp 路径当作项目默认值。perf 还要求预览场景输出指定格式的采样 JSON，现有战斗场景不能直接当作已经支持该协议。

命令路径中的机器信息不写进 skill。依赖只在真正录制或测量时准备；安装这些说明不会自动安装引擎、Python、音视频工具或付费服务。

## 固定来源与本地适配

精确仓库、提交、文件校验值及改动说明见 [sources.json](sources.json)。副本固定在安装时的提交，不在新电脑启动时自动拉取 GitHub。

| 本地名称 | 来源 |
| --- | --- |
| sprite-animation | ProkStudio/skills 的 skills/game/2d/sprite-animation |
| fx-craft | twglhk/gamedev-agent-skills 的 skills/fx-craft |
| animators-survival-kit | sumyunq/custom_skills 的 skills/animatorsSurvivalKit |
| action-choreography-reference | snowfrost/skill-movie 的 action-choreography-reference |

fx-craft 的上游 MIT 许可随附在其目录中。ProkStudio 仓库根许可只覆盖集合脚手架，不据此宣称 sprite-animation 为 MIT；另两个来源未见根级许可文件。各来源的许可状态分别记录在 sources.json，未给整包追加统一第三方授权声明。

统一入口由本项目维护。原 skill 的设计资料保留；本地仅做命名/元数据兼容、项目适配说明和缺失关联引用的替换。更新时对照固定提交与本地改动，先核对 references，再覆盖，不直接运行上游整仓库安装器。
