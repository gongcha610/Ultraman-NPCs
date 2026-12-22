# UFE 奥特曼 NPC · Lua 源码

[English](README.en.md)

这是 Garry’s Mod 沙盒用的五作 NPC 运行代码，包含 628 个 Lua 文件。177 个生成项包含不同形态，以及友军版和敌军版。

| 作品 | 代号 | 生成项 |
| --- | --- | ---: |
| 格斗进化 3 | FE3 | 50 |
| 格斗进化重生 | FER | 34 |
| 格斗进化 0 | FE0 | 17 |
| 奈克瑟斯 | NX | 15 |
| 全明星编年史 | ASC | 61 |

## 运行条件

角色使用 GMod 内置的 `base_nextbot`。无需安装 VJ Base、DrGBase 或指定的创意工坊地图。代码已把主模组和两个扩展的脚本合并到同一棵 `lua/` 目录中。

**本源码包不能单独运行。** 模型、材质、声音、图标和相关工具均未收录。有合法使用权且与当前脚本匹配的资源时，在独立的测试用模组目录中，让 `lua/`、`models/`、`materials/` 和 `sound/` 并列。不要同时加载独立旧包和合并版，以免同名文件互相覆盖。启动沙盒，打开 **Q → NPC**，在空地分别生成两名敌对角色。确认 NPC 思考功能已开启。

## 代码入口

- [初始化与 NPC 注册](lua/autorun/ufe_duel.lua) 使用 [基础名单](lua/ufe/roster.lua)，并从 [扩展名单](lua/ufe/extra/) 读取 FE0、NX 和 ASC。
- [角色数据](lua/ufe/data/) 存放动作、技能与战斗参数。服务端的 [行为逻辑](lua/ufe/sv_actor.lua) 和 [目标选择](lua/ufe/sv_targets.lua) 使用这些数据。
- [工具](lua/weapons/gmod_tool/stools/ufe_tuner.lua) 打开 [全体设置](lua/ufe/cl_tune.lua) 或 [个人设置](lua/ufe/cl_personal.lua)。[显示语言](lua/ufe/cl_language.lua) 和 [英文翻译](lua/ufe/english.lua) 控制界面用词。

## 操作

| 控制台命令 | 用途 |
| --- | --- |
| `ufe_language zh` 或 `ufe_language en` | 切换中文或英文 |
| `ufe_tune_all` | 打开全体设置 |
| `ufe_tune_personal` | 打开场上角色列表 |
| `ufe_actions` | 对准角色查看动作回放 |
| `ufe_screen_shake 0` | 关闭自己的屏幕震动，设为 100 恢复默认 |

在 **Q → 工具 → UFE · 奥特曼 NPC → 奥特曼 NPC 调节** 也能修改设置。联机时管理员可改全体，普通玩家只能修改自己生成的角色。

## 数据与分享

角色预设保存在客户端的 `data/ufe_duel_presets.json`，全体设置保存在服务端的 `data/ufe_duel_tuning.txt`。这些文件不随源码提供。联机时，服务器可读取玩家选择的模组语言和震动强度。应用角色设置时会同步对应参数，预设名称保留在本机。

此副本保留了游戏运行所需的 Lua 参数表。素材文件与使用授权均未随包提供。公开发行前请分别确认代码、数据和资源的许可范围。
